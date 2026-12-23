CREATE OR ALTER PROCEDURE tlm.CrearCasoTorreHorometro
 @AlertaId bigint,@AutorId int,@Observacion nvarchar(1200),@ResponsableId int=NULL
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NULLIF(TRIM(@Observacion),N'') IS NULL THROW 51100,N'Registra una observación antes de crear el caso.',1;
 BEGIN TRY
  BEGIN TRAN;
  DECLARE @contrato bigint,@ppu varchar(20),@motivo varchar(24),@caso bigint,@fin date;
  SELECT @contrato=ContratoId,@motivo=Motivo FROM tlm.AlertaHorometro WHERE AlertaId=@AlertaId;
  IF @contrato IS NULL THROW 51101,N'Alerta de horómetro no encontrada.',1;
  SELECT @ppu=PPU,@fin=Fin FROM tlm.Contrato WITH (UPDLOCK,HOLDLOCK) WHERE ContratoId=@contrato;
  SELECT @caso=CasoId FROM tlm.CasoAlertaHorometro WHERE AlertaId=@AlertaId;
  IF @caso IS NOT NULL
  BEGIN
   COMMIT; SELECT @caso AS CasoId,CAST(0 AS bit) AS Creado; RETURN;
  END;
  IF @fin IS NOT NULL THROW 51102,N'Contrato cerrado; consulta el historial.',1;
  SELECT TOP (1) @caso=CasoId FROM tlm.Caso WITH (UPDLOCK,HOLDLOCK)
  WHERE ContratoId=@contrato AND Tipo='HOROMETRO' AND Motivo=@motivo
    AND Estado IN ('ABIERTO','EN_ATENCION','EN_ESPERA_CIERRE') ORDER BY CasoId DESC;
  DECLARE @creado bit=0;
  IF @caso IS NULL
  BEGIN
   INSERT tlm.Caso(Tipo,PPU,ContratoId,Motivo,AutorId,ResponsableId)
   VALUES ('HOROMETRO',@ppu,@contrato,@motivo,@AutorId,@ResponsableId);
   SET @caso=CONVERT(bigint,SCOPE_IDENTITY()); SET @creado=1;
  END;
  INSERT tlm.CasoAlertaHorometro(AlertaId,ContratoId,CasoId) VALUES (@AlertaId,@contrato,@caso);
  INSERT tlm.ObservacionCaso(CasoId,AutorId,Evento,Texto)
   VALUES (@caso,@AutorId,CASE WHEN @creado=1 THEN 'CREADO_PARA_TORRE' ELSE 'ALERTA_VINCULADA' END,TRIM(@Observacion));
  COMMIT;
  SELECT @caso AS CasoId,@creado AS Creado;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE tlm.CerrarCaso
 @CasoId bigint,@AutorId int,@Motivo nvarchar(1200),@EvidenciaUri nvarchar(1000)
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NULLIF(TRIM(@Motivo),N'') IS NULL OR NULLIF(TRIM(@EvidenciaUri),N'') IS NULL
  THROW 51103,N'El cierre requiere motivo y evidencia.',1;
 BEGIN TRY
  BEGIN TRAN;
  UPDATE tlm.Caso SET Estado='RESUELTO',CerradoUtc=SYSUTCDATETIME(),MotivoCierre=@Motivo,EvidenciaCierreUri=@EvidenciaUri
   WHERE CasoId=@CasoId AND Estado IN ('ABIERTO','EN_ATENCION','EN_ESPERA_CIERRE');
  IF @@ROWCOUNT=0 THROW 51104,N'No hay un caso activo para cerrar.',1;
  INSERT tlm.ObservacionCaso(CasoId,AutorId,Evento,Texto) VALUES (@CasoId,@AutorId,'RESUELTO',@Motivo);
  COMMIT;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE tlm.CerrarContrato
 @ContratoId bigint,@FechaFin date,@Final_h decimal(14,3),@AutorId int
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRY
  BEGIN TRAN;
  DECLARE @inicio date,@fin date,@base decimal(14,3),@ultimo decimal(14,3);
  SELECT @inicio=Inicio,@fin=Fin,@base=Inicial_h FROM tlm.Contrato WITH (UPDLOCK,HOLDLOCK) WHERE ContratoId=@ContratoId;
  SELECT TOP (1) @ultimo=Final_h FROM tlm.vCierreDiario
   WHERE ContratoId=@ContratoId AND Dia<=@FechaFin AND Final_h IS NOT NULL ORDER BY Dia DESC;
  IF @inicio IS NULL OR @fin IS NOT NULL OR @FechaFin IS NULL OR @FechaFin<@inicio OR
      @Final_h IS NULL OR @Final_h<@base OR @Final_h<COALESCE(@ultimo,@base)
   THROW 51105,N'Contrato o lectura final de cierre inválidos.',1;
  IF EXISTS (SELECT 1 FROM tlm.DiaHorometro WHERE ContratoId=@ContratoId AND Dia>@FechaFin AND Cerrado=1)
   THROW 51106,N'Hay días de producción cerrados posteriores a la fecha de cierre.',1;
  IF EXISTS (SELECT 1 FROM tlm.StandByComercial WHERE ContratoId=@ContratoId AND Inicio>@FechaFin)
   THROW 51107,N'Revisa las pausas comerciales programadas después del cierre.',1;
  UPDATE tlm.Contrato SET Fin=@FechaFin,Final_h=@Final_h,Revision=Revision+1 WHERE ContratoId=@ContratoId;
  UPDATE tlm.StandByComercial SET Fin=@FechaFin WHERE ContratoId=@ContratoId AND (Fin IS NULL OR Fin>@FechaFin);
  DECLARE @archivados TABLE (CasoId bigint PRIMARY KEY);
  UPDATE tlm.Caso SET Estado='ARCHIVADO',CerradoUtc=SYSUTCDATETIME()
  OUTPUT inserted.CasoId INTO @archivados
  WHERE ContratoId=@ContratoId AND Tipo='HOROMETRO' AND Estado IN ('ABIERTO','EN_ATENCION','EN_ESPERA_CIERRE');
  INSERT tlm.ObservacionCaso(CasoId,AutorId,Evento,Texto)
   SELECT CasoId,@AutorId,'ARCHIVADO',N'Archivado por cierre del contrato; se conserva el historial.' FROM @archivados;
  COMMIT;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
CREATE OR ALTER VIEW tlm.vHistorialCasoHorometro
AS
SELECT k.CasoId,k.PPU,c.NumeroContrato,c.Cliente,c.SucursalId,k.Motivo,k.Estado,
       k.CreadoUtc,k.CerradoUtc,k.ResponsableId,o.FechaUtc AS UltimaObservacionUtc,o.Texto AS UltimaObservacion
FROM tlm.Caso k JOIN tlm.Contrato c ON c.ContratoId=k.ContratoId
OUTER APPLY (SELECT TOP (1) FechaUtc,Texto FROM tlm.ObservacionCaso
             WHERE CasoId=k.CasoId ORDER BY FechaUtc DESC,ObservacionId DESC) o
WHERE k.Tipo='HOROMETRO';
GO
CREATE OR ALTER VIEW tlm.vBandejaHorometro
AS
SELECT a.AlertaId,a.ContratoId,c.PPU,c.NumeroContrato,c.Cliente,c.Proveedor,c.SucursalId,a.Dia,a.Motivo,
       d.ReportoAPI,d.Final_h,d.Avance_h,v.CasoId,k.Estado
FROM tlm.AlertaHorometro a JOIN tlm.Contrato c ON c.ContratoId=a.ContratoId
LEFT JOIN tlm.vHistorialDiario d ON d.ContratoId=a.ContratoId AND d.Dia=a.Dia
LEFT JOIN tlm.CasoAlertaHorometro v ON v.AlertaId=a.AlertaId LEFT JOIN tlm.Caso k ON k.CasoId=v.CasoId
WHERE c.Fin IS NULL AND (k.Estado IS NULL OR k.Estado NOT IN ('RESUELTO','ARCHIVADO'));
GO
CREATE OR ALTER TRIGGER tlm.TR_Informe_ValidadoInmutable ON tlm.InformeVersion
AFTER UPDATE,DELETE
AS
BEGIN
 SET NOCOUNT ON;
 IF EXISTS(SELECT 1 FROM deleted WHERE ValidadoUtc IS NOT NULL)
  THROW 51108,N'Una versión validada se conserva; crea una nueva versión.',1;
END;
GO
CREATE OR ALTER PROCEDURE tlm.ValidarInforme @InformeId bigint,@Version int,@IngenieroId int
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM tlm.Usuario WHERE UsuarioId=@IngenieroId AND Rol='INGENIERIA')
  THROW 51109,N'Solo Ingeniería valida informes.',1;
 DECLARE @max tinyint;
 SELECT @max=MAX(CASE a.SeveridadOrigen WHEN 'CRITICA' THEN 4 WHEN 'ALTA' THEN 3 WHEN 'MEDIA' THEN 2 ELSE 1 END)
 FROM tlm.InformeAlerta i JOIN tlm.AlertaTecnica a ON a.AlertaTecnicaId=i.AlertaTecnicaId WHERE i.InformeId=@InformeId;
 IF @max IS NULL THROW 51110,N'Vincula al menos una alerta al informe antes de validar.',1;
 UPDATE tlm.InformeVersion SET ValidadoUtc=SYSUTCDATETIME(),ValidadoPor=@IngenieroId
 WHERE InformeId=@InformeId AND Version=@Version AND ValidadoUtc IS NULL
 AND (CASE Severidad WHEN 'CRITICA' THEN 4 WHEN 'ALTA' THEN 3 WHEN 'MEDIA' THEN 2 ELSE 1 END=@max
      OR NULLIF(TRIM(JustificacionSeveridad),N'') IS NOT NULL);
 IF @@ROWCOUNT=0 THROW 51111,N'Versión no disponible o justificación de severidad faltante.',1;
END;
GO
CREATE OR ALTER PROCEDURE tlm.PonerCorreoEnCola @CorreoId bigint
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRY
  BEGIN TRAN;
  DECLARE @sucursal int,@alerta bigint,@estado varchar(12);
  SELECT @sucursal=SucursalId,@alerta=AlertaUrgenteId,@estado=Estado
  FROM tlm.Correo WITH (UPDLOCK,HOLDLOCK) WHERE CorreoId=@CorreoId;
  IF @estado IS NULL OR @estado<>'BORRADOR' THROW 51112,N'El correo debe estar en borrador.',1;
  IF @alerta IS NOT NULL AND NOT EXISTS(SELECT 1 FROM tlm.AlertaTecnica WHERE AlertaTecnicaId=@alerta
    AND SucursalId=@sucursal AND Urgente=1 AND SeveridadOrigen='CRITICA')
   THROW 51113,N'El aviso inmediato exige una alerta crítica urgente de la sucursal.',1;
  IF @alerta IS NULL AND NOT EXISTS(SELECT 1 FROM tlm.CorreoInforme WHERE CorreoId=@CorreoId)
   THROW 51114,N'Agrega los informes al correo consolidado.',1;
  IF EXISTS(SELECT 1 FROM tlm.CorreoInforme ci JOIN tlm.Informe i ON i.InformeId=ci.InformeId
      JOIN tlm.InformeVersion v ON v.InformeId=ci.InformeId AND v.Version=ci.Version
      WHERE ci.CorreoId=@CorreoId AND (v.ValidadoUtc IS NULL OR i.SucursalId<>@sucursal
        OR (NULLIF(TRIM(v.AdjPdfUri),N'') IS NULL AND NULLIF(TRIM(v.EnlaceInterno),N'') IS NULL)))
   THROW 51115,N'Usa versiones validadas, de la misma sucursal y con PDF o enlace interno.',1;
  IF NOT EXISTS(SELECT 1 FROM tlm.CorreoDestinatario WHERE CorreoId=@CorreoId)
   INSERT tlm.CorreoDestinatario(CorreoId,Correo,Clase)
    SELECT @CorreoId,Correo,Clase FROM tlm.DestinatarioSucursal WHERE SucursalId=@sucursal AND Activo=1;
  IF NOT EXISTS(SELECT 1 FROM tlm.CorreoDestinatario WHERE CorreoId=@CorreoId AND Clase='PARA')
   THROW 51116,N'Configura al menos un destinatario principal.',1;
  UPDATE tlm.Correo SET Estado='PENDIENTE',Prioridad=CASE WHEN @alerta IS NULL THEN 0 ELSE 1 END
   WHERE CorreoId=@CorreoId;
  COMMIT;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
