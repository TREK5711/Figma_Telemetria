CREATE OR ALTER VIEW tlm.vCierreDiario
AS
SELECT d.ContratoId,d.Dia,d.Cerrado,d.ReportoAPI,
       o.Valor_h AS ValorOrigen_h,c.FinalManual_h,
       COALESCE(c.FinalManual_h,CASE WHEN o.EsValida=1 THEN o.Valor_h END) AS Final_h,
       COALESCE(c.Clasificacion,'REAL') AS Clasificacion
FROM tlm.DiaHorometro d
LEFT JOIN tlm.LecturaOrigen o ON o.LecturaId=d.LecturaId
OUTER APPLY (
 SELECT TOP (1) x.FinalManual_h,x.Clasificacion
 FROM tlm.CambioDia x WHERE x.ContratoId=d.ContratoId AND x.Dia=d.Dia
 ORDER BY x.ConfirmacionId DESC
) c;
GO
CREATE OR ALTER VIEW tlm.vHistorialDiario
AS
WITH Lecturas AS (
 SELECT d.*,c.PPU,c.NumeroContrato,c.SucursalId,c.Cliente,
        CASE WHEN d.Dia=c.Inicio THEN c.Inicial_h ELSE p.Final_h END AS Inicial_h
 FROM tlm.vCierreDiario d JOIN tlm.Contrato c ON c.ContratoId=d.ContratoId
 LEFT JOIN tlm.vCierreDiario p ON p.ContratoId=d.ContratoId
      AND p.Dia=DATEADD(day,-1,d.Dia) AND p.Cerrado=1
 WHERE d.Dia>=c.Inicio AND (c.Fin IS NULL OR d.Dia<=c.Fin)
)
SELECT *,CASE WHEN Cerrado=1 AND Final_h>=Inicial_h THEN Final_h-Inicial_h END AS Avance_h,
 CASE WHEN Cerrado=0 THEN 'DIA_ABIERTO'
      WHEN Final_h IS NULL AND ReportoAPI=0 THEN 'SIN_TRANSMISION'
      WHEN Final_h IS NULL THEN 'LECTURA_NO_VALIDA'
      WHEN Inicial_h IS NULL THEN 'SIN_LECTURA_ANTERIOR'
      WHEN Final_h<Inicial_h THEN 'RETROCESO' ELSE 'CALCULADO' END AS Calidad
FROM Lecturas;
GO
CREATE OR ALTER VIEW tlm.vResumenHorometroMensual
AS
SELECT ContratoId,PPU,NumeroContrato,SucursalId,Cliente,
 DATEFROMPARTS(YEAR(Dia),MONTH(Dia),1) AS Mes,
 COUNT(Avance_h) AS DiasCalculados,COUNT(*)-COUNT(Avance_h) AS DiasSinCalculo,
 SUM(Avance_h) AS AvanceTotal_h,
 SUM(CASE WHEN Avance_h IS NOT NULL THEN CASE WHEN Clasificacion='REAL' THEN Avance_h ELSE 0 END END) AS AvanceReal_h,
 SUM(CASE WHEN Avance_h IS NOT NULL THEN CASE WHEN Clasificacion='SB' THEN Avance_h ELSE 0 END END) AS StandBy_h,
 SUM(CASE WHEN Avance_h IS NOT NULL THEN CASE WHEN Clasificacion='RT' THEN Avance_h ELSE 0 END END) AS RevisionTecnica_h,
 SUM(CASE WHEN Avance_h IS NOT NULL THEN CASE WHEN Clasificacion='NC' THEN Avance_h ELSE 0 END END) AS NegociacionComercial_h
FROM tlm.vHistorialDiario WHERE Cerrado=1
GROUP BY ContratoId,PPU,NumeroContrato,SucursalId,Cliente,DATEFROMPARTS(YEAR(Dia),MONTH(Dia),1);
GO
CREATE OR ALTER VIEW tlm.vBitacoraConfirmacion
AS
SELECT b.ConfirmacionId,b.ContratoId,c.PPU,c.NumeroContrato,b.Revision,
       b.FechaUtc,b.AutorId,u.Nombre AS Autor,b.Observacion,x.Dia,
       x.InicialAnterior_h,x.FinalAnterior_h,x.FinalManual_h,x.ClasificacionAnterior,x.Clasificacion
FROM tlm.Confirmacion b JOIN tlm.Contrato c ON c.ContratoId=b.ContratoId
JOIN tlm.Usuario u ON u.UsuarioId=b.AutorId
JOIN tlm.CambioDia x ON x.ContratoId=b.ContratoId AND x.ConfirmacionId=b.ConfirmacionId;
GO
CREATE TYPE tlm.LoteCambios AS TABLE (
 Dia date NOT NULL PRIMARY KEY, ModoFinal varchar(10) NOT NULL,
 NuevoFinal_h decimal(14,3) NULL, Clasificacion varchar(4) NULL
);
GO
CREATE OR ALTER PROCEDURE tlm.ConfirmarLecturas
 @ContratoId bigint,@RevisionEsperada bigint,@SolicitudId uniqueidentifier,
 @AutorId int,@Cambios tlm.LoteCambios READONLY,@Observacion nvarchar(1200)=NULL
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRY
  BEGIN TRAN;
  DECLARE @rev bigint,@inicio date,@fin date,@id bigint;
  SELECT @rev=Revision,@inicio=Inicio,@fin=Fin FROM tlm.Contrato WITH (UPDLOCK,HOLDLOCK)
  WHERE ContratoId=@ContratoId;
  IF @rev IS NULL THROW 51001,N'Contrato no encontrado.',1;
  SELECT @id=ConfirmacionId FROM tlm.Confirmacion WHERE ContratoId=@ContratoId AND SolicitudId=@SolicitudId;
  IF @id IS NOT NULL
  BEGIN
   COMMIT;
   SELECT ConfirmacionId,Revision FROM tlm.Confirmacion WHERE ConfirmacionId=@id;
   RETURN;
  END;
  IF @fin IS NOT NULL OR @RevisionEsperada IS NULL OR @rev<>@RevisionEsperada
   THROW 51002,N'Contrato cerrado o revisión desactualizada; vuelve a cargar la ficha.',1;
  IF @SolicitudId IS NULL OR NOT EXISTS (SELECT 1 FROM @Cambios)
   THROW 51003,N'Se necesita identificador de solicitud y al menos una fila.',1;
  IF EXISTS (SELECT 1 FROM @Cambios x LEFT JOIN tlm.DiaHorometro d
             ON d.ContratoId=@ContratoId AND d.Dia=x.Dia
             WHERE d.Dia IS NULL OR x.Dia<@inicio OR
                  x.ModoFinal NOT IN ('CONSERVAR','MANUAL','ORIGEN') OR
                  (x.ModoFinal='MANUAL' AND (x.NuevoFinal_h IS NULL OR x.NuevoFinal_h<0)) OR
                  (x.ModoFinal<>'MANUAL' AND x.NuevoFinal_h IS NOT NULL) OR
                  (x.Clasificacion IS NOT NULL AND x.Clasificacion NOT IN ('REAL','SB','RT','NC')))
   THROW 51004,N'Día, lectura manual o clasificación inválidos.',1;
  INSERT tlm.Confirmacion(ContratoId,SolicitudId,Revision,AutorId,Observacion)
   VALUES (@ContratoId,@SolicitudId,@rev+1,@AutorId,NULLIF(TRIM(@Observacion),N''));
  SET @id=CONVERT(bigint,SCOPE_IDENTITY());
  INSERT tlm.CambioDia(ContratoId,ConfirmacionId,Dia,FinalManual_h,Clasificacion,
                      InicialAnterior_h,FinalAnterior_h,ClasificacionAnterior)
  SELECT @ContratoId,@id,x.Dia,
         CASE x.ModoFinal WHEN 'MANUAL' THEN x.NuevoFinal_h WHEN 'CONSERVAR' THEN d.FinalManual_h END,
         COALESCE(x.Clasificacion,d.Clasificacion),d.Inicial_h,d.Final_h,d.Clasificacion
  FROM @Cambios x JOIN tlm.vHistorialDiario d ON d.ContratoId=@ContratoId AND d.Dia=x.Dia;
  IF EXISTS (SELECT 1 FROM tlm.vHistorialDiario d WHERE d.ContratoId=@ContratoId AND d.Final_h<d.Inicial_h
     AND EXISTS (SELECT 1 FROM @Cambios x WHERE x.Dia=d.Dia OR x.Dia=DATEADD(day,-1,d.Dia)))
   THROW 51005,N'El ajuste produce un retroceso en el día editado o en el siguiente.',1;
  UPDATE tlm.Contrato SET Revision=@rev+1 WHERE ContratoId=@ContratoId;
  COMMIT;
  SELECT @id AS ConfirmacionId,@rev+1 AS Revision;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
CREATE OR ALTER VIEW tlm.vCandidatasHorometro
AS
WITH Cero AS (
 SELECT h.ContratoId,h.Dia,
   DATEDIFF(day,CONVERT(date,'20000101'),h.Dia)-ROW_NUMBER() OVER(PARTITION BY h.ContratoId ORDER BY h.Dia) AS Isla
 FROM tlm.vHistorialDiario h JOIN tlm.Contrato c ON c.ContratoId=h.ContratoId
 WHERE c.Fin IS NULL AND h.Avance_h=0
   AND NOT EXISTS (SELECT 1 FROM tlm.StandByComercial s WHERE s.ContratoId=h.ContratoId
                   AND h.Dia>=s.Inicio AND (s.Fin IS NULL OR h.Dia<=s.Fin))
), Racha AS (
 SELECT ContratoId,Dia,ROW_NUMBER() OVER(PARTITION BY ContratoId,Isla ORDER BY Dia) AS DiasCero
 FROM Cero
)
SELECT r.ContratoId,r.Dia,CONVERT(varchar(24),'SIN_AVANCE') AS Motivo
 FROM Racha r CROSS JOIN tlm.PoliticaHorometro p WHERE p.Habilitada=1 AND r.DiasCero=p.DiasSinAvance
UNION ALL
SELECT h.ContratoId,h.Dia,CONVERT(varchar(24),'SIN_TRANSMISION')
FROM tlm.vHistorialDiario h JOIN tlm.Contrato c ON c.ContratoId=h.ContratoId
WHERE c.Fin IS NULL AND h.Cerrado=1 AND h.ReportoAPI=0
UNION ALL
SELECT h.ContratoId,h.Dia,CONVERT(varchar(24),'LECTURA_NO_VALIDA')
FROM tlm.vHistorialDiario h JOIN tlm.Contrato c ON c.ContratoId=h.ContratoId
WHERE c.Fin IS NULL AND h.Cerrado=1 AND (h.Calidad='RETROCESO' OR h.Calidad='LECTURA_NO_VALIDA');
GO
CREATE OR ALTER PROCEDURE tlm.GenerarAlertasHorometro @DiaDesde date,@DiaHasta date
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @DiaDesde IS NULL OR @DiaHasta IS NULL OR @DiaDesde>@DiaHasta
  THROW 51006,N'Indica un intervalo válido.',1;
 INSERT tlm.AlertaHorometro(ContratoId,Dia,Motivo)
 SELECT q.ContratoId,q.Dia,q.Motivo FROM tlm.vCandidatasHorometro q
 WHERE q.Dia BETWEEN @DiaDesde AND @DiaHasta AND NOT EXISTS (
   SELECT 1 FROM tlm.AlertaHorometro a WITH (UPDLOCK,HOLDLOCK)
   WHERE a.ContratoId=q.ContratoId AND a.Dia=q.Dia AND a.Motivo=q.Motivo
 );
END;
GO
