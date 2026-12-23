SET XACT_ABORT ON;
BEGIN TRY
 BEGIN TRAN;
 DECLARE @u int,@s int,@c bigint,@alerta bigint,@tec bigint,@inf bigint,@mail bigint;
 DECLARE @k uniqueidentifier=NEWID(),@l uniqueidentifier=NEWID(),@m uniqueidentifier=NEWID();
 INSERT tlm.Usuario(Identidad,Nombre,Rol) VALUES(N'qa.telemetria',N'Ingeniería de prueba','INGENIERIA');
 SET @u=CONVERT(int,SCOPE_IDENTITY());
 INSERT tlm.Sucursal(Nombre) VALUES(N'Sucursal QA Telemetría'); SET @s=CONVERT(int,SCOPE_IDENTITY());
 INSERT tlm.Equipo(PPU,Tipo) VALUES('QADEMO01',N'Excavadora');
 INSERT tlm.Contrato(PPU,NumeroContrato,Cliente,SucursalId,Proveedor,Inicio,Inicial_h)
  VALUES('QADEMO01','4501-QA',N'Cliente de prueba',@s,N'Proveedor de prueba','20261201',2820);
 SET @c=CONVERT(bigint,SCOPE_IDENTITY());
 INSERT tlm.LecturaOrigen(ContratoId,Dia,ClaveProveedor,MedidoUtc,Valor_h,EsValida)
 SELECT @c,x.Dia,x.Clave,CONVERT(datetime2(0),x.Dia),x.Valor,1
 FROM (VALUES(CONVERT(date,'20261201'),N'm1',2828),(CONVERT(date,'20261202'),N'm2',2835),
  (CONVERT(date,'20261203'),N'm3',2844),(CONVERT(date,'20261204'),N'm4',2844),
  (CONVERT(date,'20261205'),N'm5',2844)) x(Dia,Clave,Valor);
 INSERT tlm.DiaHorometro(ContratoId,Dia,Cerrado,ReportoAPI,LecturaId)
  SELECT ContratoId,Dia,1,1,LecturaId FROM tlm.LecturaOrigen WHERE ContratoId=@c;
 INSERT tlm.DiaHorometro(ContratoId,Dia,Cerrado,ReportoAPI) VALUES (@c,'20261206',1,0);
 IF NOT EXISTS(SELECT 1 FROM tlm.vHistorialDiario WHERE ContratoId=@c AND Dia='20261206'
               AND Avance_h IS NULL AND Calidad='SIN_TRANSMISION')
  THROW 51901,N'El día no transmitido no debe computar cero.',1;
 IF NOT EXISTS(SELECT 1 FROM tlm.vResumenHorometroMensual WHERE ContratoId=@c
               AND AvanceTotal_h=24 AND AvanceReal_h=24 AND DiasSinCalculo=1)
  THROW 51902,N'El resumen inicial no coincide.',1;
 DECLARE @lote tlm.LoteCambios;
 INSERT @lote VALUES ('20261201','CONSERVAR',NULL,'SB'),('20261202','CONSERVAR',NULL,'NC'),('20261203','MANUAL',2841,'RT');
 EXEC tlm.ConfirmarLecturas @c,0,@k,@u,@lote,N'Prueba: asignación y ajuste del día 03.';
 EXEC tlm.ConfirmarLecturas @c,0,@k,@u,@lote,N'Prueba: reintento de la misma solicitud.';
 IF (SELECT COUNT(*) FROM tlm.Confirmacion WHERE ContratoId=@c)<>1
  THROW 51903,N'El reintento duplicó la confirmación.',1;
 IF NOT EXISTS(SELECT 1 FROM tlm.vResumenHorometroMensual WHERE ContratoId=@c AND AvanceTotal_h=24
       AND AvanceReal_h=3 AND StandBy_h=8 AND RevisionTecnica_h=6 AND NegociacionComercial_h=7)
  THROW 51904,N'La distribución de horas o el recálculo del día siguiente no coincide.',1;
 IF NOT EXISTS(SELECT 1 FROM tlm.LecturaOrigen WHERE ContratoId=@c AND Dia='20261203' AND Valor_h=2844)
  THROW 51905,N'La confirmación no debe alterar la lectura de origen.',1;
 EXEC tlm.GenerarAlertasHorometro '20261206','20261206';
 SELECT @alerta=AlertaId FROM tlm.AlertaHorometro WHERE ContratoId=@c AND Dia='20261206' AND Motivo='SIN_TRANSMISION';
 EXEC tlm.CrearCasoTorreHorometro @alerta,@u,N'Revisar disponibilidad del reporte del proveedor.';
 EXEC tlm.CrearCasoTorreHorometro @alerta,@u,N'Reintento de la misma alerta.';
 IF (SELECT COUNT(*) FROM tlm.Caso WHERE ContratoId=@c AND Tipo='HOROMETRO')<>1
  THROW 51906,N'Se duplicó el caso de Torre.',1;
 EXEC tlm.CerrarContrato @c,'20261206',2844,@u;
 IF NOT EXISTS(SELECT 1 FROM tlm.vHistorialCasoHorometro WHERE ContratoId=@c AND Estado='ARCHIVADO')
    OR EXISTS(SELECT 1 FROM tlm.vBandejaHorometro WHERE ContratoId=@c)
  THROW 51907,N'El cierre debe archivar el caso y retirarlo de la bandeja.',1;
 INSERT tlm.Contrato(PPU,NumeroContrato,Cliente,SucursalId,Proveedor,Inicio,Inicial_h)
  VALUES('QADEMO01','4502-QA',N'Cliente de prueba',@s,N'Proveedor de prueba','20261207',2844);
 IF NOT EXISTS(SELECT 1 FROM tlm.Contrato WHERE PPU='QADEMO01' AND NumeroContrato='4502-QA' AND Fin IS NULL)
  THROW 51908,N'El otro contrato de la misma PPU debe conservar su vigencia.',1;
 INSERT tlm.DestinatarioSucursal VALUES(@s,N'destino@example.invalid','PARA',1);
 INSERT tlm.AlertaTecnica(PPU,SucursalId,Fuente,IdExterno,EventoUtc,Codigo,DescripcionOrigen,SeveridadOrigen,Urgente)
  VALUES('QADEMO01',@s,N'QA',N'evento-1',SYSUTCDATETIME(),N'QA-01',N'Evento simulado','CRITICA',1);
 SET @tec=CONVERT(bigint,SCOPE_IDENTITY());
 INSERT tlm.Correo(SolicitudId,SucursalId,AutorId,AlertaUrgenteId,Asunto,Cuerpo)
  VALUES(@l,@s,@u,@tec,N'Aviso inmediato QA',N'No requiere informe previo.');
 SET @mail=CONVERT(bigint,SCOPE_IDENTITY());
 EXEC tlm.PonerCorreoEnCola @mail;
 IF NOT EXISTS(SELECT 1 FROM tlm.Correo WHERE CorreoId=@mail AND Estado='PENDIENTE' AND Prioridad=1)
  THROW 51909,N'El aviso urgente debe poder encolarse antes del informe.',1;
 INSERT tlm.Informe(PPU,SucursalId) VALUES ('QADEMO01',@s); SET @inf=CONVERT(bigint,SCOPE_IDENTITY());
 INSERT tlm.InformeAlerta VALUES(@inf,@tec,'QADEMO01');
 INSERT tlm.InformeVersion(InformeId,Version,AutorId,Severidad,Analisis,Acciones,EnlaceInterno)
  VALUES(@inf,1,@u,'CRITICA',N'Análisis QA',N'Acciones QA',N'/interno/prueba');
 EXEC tlm.ValidarInforme @inf,1,@u;
 INSERT tlm.Correo(SolicitudId,SucursalId,AutorId,Asunto,Cuerpo)
  VALUES(@m,@s,@u,N'Consolidado QA',N'Informe validado de prueba.');
 SET @mail=CONVERT(bigint,SCOPE_IDENTITY());
 INSERT tlm.CorreoInforme VALUES(@mail,@inf,1);
 EXEC tlm.PonerCorreoEnCola @mail;
 IF NOT EXISTS(SELECT 1 FROM tlm.Correo WHERE CorreoId=@mail AND Estado='PENDIENTE' AND Prioridad=0)
  THROW 51910,N'El consolidado validado debe quedar en cola normal.',1;
 ROLLBACK;
 SELECT N'Prueba completada; datos de prueba revertidos.' AS Resultado;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;
