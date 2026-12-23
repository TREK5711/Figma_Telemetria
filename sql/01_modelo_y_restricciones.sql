CREATE SCHEMA tlm AUTHORIZATION dbo;
GO
SET XACT_ABORT ON;
BEGIN TRAN;

CREATE TABLE tlm.Usuario (
 UsuarioId int IDENTITY PRIMARY KEY, Identidad nvarchar(180) NOT NULL UNIQUE,
 Nombre nvarchar(150) NOT NULL, Rol varchar(20) NOT NULL,
 CHECK (Rol IN ('INGENIERIA','TORRE','COMERCIAL','TALLER','INTEGRACION','CONSULTA'))
);
CREATE TABLE tlm.Sucursal (
 SucursalId int IDENTITY PRIMARY KEY, Nombre nvarchar(100) NOT NULL UNIQUE
);
CREATE TABLE tlm.Equipo (
 PPU varchar(20) PRIMARY KEY, Serie nvarchar(80), Tipo nvarchar(100),
 Marca nvarchar(80), Modelo nvarchar(80), Anio smallint
);
CREATE TABLE tlm.Contrato (
 ContratoId bigint IDENTITY PRIMARY KEY,
 PPU varchar(20) NOT NULL REFERENCES tlm.Equipo(PPU),
 NumeroContrato nvarchar(40) NOT NULL, Cliente nvarchar(150) NOT NULL, Faena nvarchar(120),
 SucursalId int NOT NULL REFERENCES tlm.Sucursal(SucursalId),
 ResponsableId int REFERENCES tlm.Usuario(UsuarioId), Proveedor nvarchar(100) NOT NULL,
 Inicio date NOT NULL, Fin date NULL, Inicial_h decimal(14,3) NOT NULL,
 Final_h decimal(14,3) NULL, Revision bigint NOT NULL DEFAULT 0,
 UNIQUE (PPU,NumeroContrato),
 CHECK (Inicial_h>=0 AND ((Fin IS NULL AND Final_h IS NULL) OR
       (Fin IS NOT NULL AND Fin>=Inicio AND Final_h IS NOT NULL AND Final_h>=Inicial_h)))
);
CREATE TABLE tlm.StandByComercial (
 StandById bigint IDENTITY PRIMARY KEY,
 ContratoId bigint NOT NULL REFERENCES tlm.Contrato(ContratoId),
 Inicio date NOT NULL, Fin date NULL, ProximaRevision date NOT NULL,
 Motivo nvarchar(400) NOT NULL, Observacion nvarchar(1200),
 ResponsableId int NOT NULL REFERENCES tlm.Usuario(UsuarioId),
 AutorId int NOT NULL REFERENCES tlm.Usuario(UsuarioId),
 CreadoUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 CHECK ((Fin IS NULL OR Fin>=Inicio) AND ProximaRevision>=Inicio)
);
CREATE UNIQUE INDEX UX_StandBy_Abierto ON tlm.StandByComercial(ContratoId) WHERE Fin IS NULL;
CREATE INDEX IX_StandBy_Periodo ON tlm.StandByComercial(ContratoId,Inicio,Fin);

-- Origen inmutable: inserción solamente para el rol técnico de ingesta.
CREATE TABLE tlm.LecturaOrigen (
 LecturaId bigint IDENTITY PRIMARY KEY,
 ContratoId bigint NOT NULL REFERENCES tlm.Contrato(ContratoId), Dia date NOT NULL,
 ClaveProveedor nvarchar(150) NOT NULL, MedidoUtc datetime2(0) NOT NULL,
 RecibidoUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 Valor_h decimal(14,3) NULL, EsValida bit NOT NULL, DatoOriginal nvarchar(max),
 UNIQUE (ContratoId,ClaveProveedor), UNIQUE (ContratoId,Dia,LecturaId),
 CHECK (EsValida=0 OR (Valor_h IS NOT NULL AND Valor_h>=0))
);
CREATE TABLE tlm.DiaHorometro (
 ContratoId bigint NOT NULL REFERENCES tlm.Contrato(ContratoId), Dia date NOT NULL,
 Cerrado bit NOT NULL DEFAULT 0, ReportoAPI bit NOT NULL DEFAULT 0, LecturaId bigint NULL,
 PRIMARY KEY (ContratoId,Dia),
 FOREIGN KEY (ContratoId,Dia,LecturaId) REFERENCES tlm.LecturaOrigen(ContratoId,Dia,LecturaId),
 CHECK (LecturaId IS NULL OR ReportoAPI=1)
);
CREATE TABLE tlm.Confirmacion (
 ConfirmacionId bigint IDENTITY PRIMARY KEY,
 ContratoId bigint NOT NULL REFERENCES tlm.Contrato(ContratoId),
 SolicitudId uniqueidentifier NOT NULL, Revision bigint NOT NULL,
 AutorId int NOT NULL REFERENCES tlm.Usuario(UsuarioId),
 FechaUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(), Observacion nvarchar(1200),
 UNIQUE (ContratoId,SolicitudId), UNIQUE (ContratoId,Revision), UNIQUE (ContratoId,ConfirmacionId)
);
CREATE TABLE tlm.CambioDia (
 ContratoId bigint NOT NULL, ConfirmacionId bigint NOT NULL, Dia date NOT NULL,
 FinalManual_h decimal(14,3) NULL, Clasificacion varchar(4) NOT NULL,
 InicialAnterior_h decimal(14,3) NULL, FinalAnterior_h decimal(14,3) NULL,
 ClasificacionAnterior varchar(4) NOT NULL,
 PRIMARY KEY (ContratoId,ConfirmacionId,Dia),
 FOREIGN KEY (ContratoId,ConfirmacionId) REFERENCES tlm.Confirmacion(ContratoId,ConfirmacionId),
 FOREIGN KEY (ContratoId,Dia) REFERENCES tlm.DiaHorometro(ContratoId,Dia),
 CHECK (FinalManual_h IS NULL OR FinalManual_h>=0), CHECK (Clasificacion IN ('REAL','SB','RT','NC'))
);
CREATE INDEX IX_CambioDia_Ultimo ON tlm.CambioDia(ContratoId,Dia,ConfirmacionId DESC)
 INCLUDE (FinalManual_h,Clasificacion);

CREATE TABLE tlm.PoliticaHorometro (
 PoliticaId tinyint PRIMARY KEY CHECK (PoliticaId=1), DiasSinAvance smallint NOT NULL,
 Habilitada bit NOT NULL, CHECK (DiasSinAvance BETWEEN 1 AND 365)
);
INSERT tlm.PoliticaHorometro VALUES (1,3,0); -- Propuesta pendiente de validación.
CREATE TABLE tlm.AlertaHorometro (
 AlertaId bigint IDENTITY PRIMARY KEY, ContratoId bigint NOT NULL,
 Dia date NOT NULL, Motivo varchar(24) NOT NULL,
 DetectadaUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 FOREIGN KEY (ContratoId,Dia) REFERENCES tlm.DiaHorometro(ContratoId,Dia),
 CHECK (Motivo IN ('SIN_AVANCE','SIN_TRANSMISION','LECTURA_NO_VALIDA')),
 UNIQUE (ContratoId,Dia,Motivo), UNIQUE (AlertaId,ContratoId)
);
CREATE TABLE tlm.AlertaTecnica (
 AlertaTecnicaId bigint IDENTITY PRIMARY KEY,
 PPU varchar(20) NOT NULL REFERENCES tlm.Equipo(PPU),
 SucursalId int NOT NULL REFERENCES tlm.Sucursal(SucursalId),
 Fuente nvarchar(100) NOT NULL, IdExterno nvarchar(120) NOT NULL,
 EventoUtc datetime2(0) NOT NULL, Codigo nvarchar(60) NOT NULL, DescripcionOrigen nvarchar(max) NOT NULL,
 SeveridadOrigen varchar(12) NOT NULL CHECK (SeveridadOrigen IN ('CRITICA','ALTA','MEDIA','BAJA')),
 Urgente bit NOT NULL DEFAULT 0, Horometro_h decimal(14,3),
 UNIQUE(Fuente,IdExterno), UNIQUE(AlertaTecnicaId,PPU)
);
CREATE TABLE tlm.Caso (
 CasoId bigint IDENTITY PRIMARY KEY, Tipo varchar(12) NOT NULL, PPU varchar(20) NOT NULL REFERENCES tlm.Equipo(PPU),
 ContratoId bigint NULL REFERENCES tlm.Contrato(ContratoId), Motivo varchar(24) NULL,
 ClaveCorrelacion nvarchar(150) NULL, Estado varchar(18) NOT NULL DEFAULT 'ABIERTO',
 ResponsableId int NULL REFERENCES tlm.Usuario(UsuarioId), AutorId int NOT NULL REFERENCES tlm.Usuario(UsuarioId),
 OrdenTrabajo nvarchar(60), FechaSeguimiento date,
 CreadoUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(), CerradoUtc datetime2(0),
 EvidenciaCierreUri nvarchar(1000), MotivoCierre nvarchar(1200), UNIQUE(CasoId,ContratoId),
 CHECK ((Tipo='HOROMETRO' AND ContratoId IS NOT NULL AND Motivo IS NOT NULL AND ClaveCorrelacion IS NULL)
     OR (Tipo='TECNICO' AND ClaveCorrelacion IS NOT NULL)),
 CHECK (Estado IN ('ABIERTO','EN_ATENCION','EN_ESPERA_CIERRE','RESUELTO','ARCHIVADO')),
 CHECK (Estado<>'EN_ESPERA_CIERRE' OR FechaSeguimiento IS NOT NULL),
 CHECK (Estado<>'RESUELTO' OR (CerradoUtc IS NOT NULL AND EvidenciaCierreUri IS NOT NULL AND MotivoCierre IS NOT NULL))
);
CREATE UNIQUE INDEX UX_Caso_Tecnico ON tlm.Caso(ClaveCorrelacion) WHERE ClaveCorrelacion IS NOT NULL;
CREATE INDEX IX_Caso_Contrato ON tlm.Caso(ContratoId,Tipo,Motivo,Estado);
CREATE TABLE tlm.CasoAlertaHorometro (
 AlertaId bigint PRIMARY KEY, ContratoId bigint NOT NULL, CasoId bigint NOT NULL,
 FOREIGN KEY (AlertaId,ContratoId) REFERENCES tlm.AlertaHorometro(AlertaId,ContratoId),
 FOREIGN KEY (CasoId,ContratoId) REFERENCES tlm.Caso(CasoId,ContratoId)
);
CREATE TABLE tlm.ObservacionCaso (
 ObservacionId bigint IDENTITY PRIMARY KEY, CasoId bigint NOT NULL REFERENCES tlm.Caso(CasoId),
 AutorId int NOT NULL REFERENCES tlm.Usuario(UsuarioId), FechaUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 Evento varchar(20) NOT NULL, Texto nvarchar(1200) NOT NULL
);
CREATE INDEX IX_ObservacionCaso ON tlm.ObservacionCaso(CasoId,FechaUtc DESC,ObservacionId DESC);

CREATE TABLE tlm.Informe (
 InformeId bigint IDENTITY PRIMARY KEY, PPU varchar(20) NOT NULL REFERENCES tlm.Equipo(PPU),
 SucursalId int NOT NULL REFERENCES tlm.Sucursal(SucursalId),
 CreadoUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(), UNIQUE(InformeId,PPU)
);
CREATE TABLE tlm.InformeAlerta (
 InformeId bigint NOT NULL, AlertaTecnicaId bigint NOT NULL, PPU varchar(20) NOT NULL,
 PRIMARY KEY(InformeId,AlertaTecnicaId),
 FOREIGN KEY(InformeId,PPU) REFERENCES tlm.Informe(InformeId,PPU),
 FOREIGN KEY(AlertaTecnicaId,PPU) REFERENCES tlm.AlertaTecnica(AlertaTecnicaId,PPU)
);
CREATE TABLE tlm.InformeVersion (
 InformeId bigint NOT NULL REFERENCES tlm.Informe(InformeId), Version int NOT NULL CHECK (Version>0),
 AutorId int NOT NULL REFERENCES tlm.Usuario(UsuarioId), CreadoUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 Severidad varchar(12) NOT NULL CHECK (Severidad IN ('CRITICA','ALTA','MEDIA','BAJA')),
 JustificacionSeveridad nvarchar(600), Analisis nvarchar(max) NOT NULL, Acciones nvarchar(max) NOT NULL,
 Consecuencia nvarchar(max), Observacion nvarchar(1200), AdjPdfUri nvarchar(1000), EnlaceInterno nvarchar(1000),
 ValidadoPor int REFERENCES tlm.Usuario(UsuarioId), ValidadoUtc datetime2(0),
 PRIMARY KEY(InformeId,Version),
 CHECK ((ValidadoPor IS NULL AND ValidadoUtc IS NULL) OR (ValidadoPor IS NOT NULL AND ValidadoUtc IS NOT NULL))
);
CREATE TABLE tlm.DestinatarioSucursal (
 SucursalId int NOT NULL REFERENCES tlm.Sucursal(SucursalId), Correo nvarchar(254) NOT NULL,
 Clase varchar(3) NOT NULL CHECK (Clase IN ('PARA','CC')), Activo bit NOT NULL DEFAULT 1,
 PRIMARY KEY(SucursalId,Correo,Clase)
);
CREATE TABLE tlm.Correo (
 CorreoId bigint IDENTITY PRIMARY KEY, SolicitudId uniqueidentifier NOT NULL UNIQUE,
 SucursalId int NOT NULL REFERENCES tlm.Sucursal(SucursalId), CasoId bigint REFERENCES tlm.Caso(CasoId),
 AlertaUrgenteId bigint REFERENCES tlm.AlertaTecnica(AlertaTecnicaId),
 AutorId int NOT NULL REFERENCES tlm.Usuario(UsuarioId), Asunto nvarchar(250) NOT NULL, Cuerpo nvarchar(max) NOT NULL,
 Prioridad tinyint NOT NULL DEFAULT 0, CreadoUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 Estado varchar(12) NOT NULL DEFAULT 'BORRADOR', EnviadoUtc datetime2(0), IdMensaje nvarchar(350),
 CHECK(Estado IN ('BORRADOR','PENDIENTE','EN_PROCESO','ENVIADO','ERROR'))
);
CREATE UNIQUE INDEX UX_Correo_IdMensaje ON tlm.Correo(IdMensaje) WHERE IdMensaje IS NOT NULL;
CREATE UNIQUE INDEX UX_Correo_Urgente ON tlm.Correo(AlertaUrgenteId) WHERE AlertaUrgenteId IS NOT NULL;
CREATE INDEX IX_Correo_Cola ON tlm.Correo(Estado,Prioridad DESC,CreadoUtc);
CREATE TABLE tlm.CorreoInforme (
 CorreoId bigint NOT NULL REFERENCES tlm.Correo(CorreoId), InformeId bigint NOT NULL, Version int NOT NULL,
 PRIMARY KEY(CorreoId,InformeId), FOREIGN KEY(InformeId,Version) REFERENCES tlm.InformeVersion(InformeId,Version)
);
CREATE TABLE tlm.CorreoDestinatario (
 CorreoId bigint NOT NULL REFERENCES tlm.Correo(CorreoId), Correo nvarchar(254) NOT NULL,
 Clase varchar(3) NOT NULL CHECK (Clase IN ('PARA','CC')), PRIMARY KEY(CorreoId,Correo,Clase)
);
CREATE TABLE tlm.CorreoIntento (
 IntentoId bigint IDENTITY PRIMARY KEY, CorreoId bigint NOT NULL REFERENCES tlm.Correo(CorreoId),
 FechaUtc datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(), Exito bit NOT NULL, Detalle nvarchar(1200)
);
CREATE TABLE tlm.CorreoRespuesta (
 RespuestaId bigint IDENTITY PRIMARY KEY, CorreoId bigint NOT NULL REFERENCES tlm.Correo(CorreoId),
 IdMensaje nvarchar(350) NOT NULL UNIQUE, RecibidoUtc datetime2(0) NOT NULL,
 DeCorreo nvarchar(254) NOT NULL, Texto nvarchar(max) NOT NULL, EvidenciaUri nvarchar(1000)
);
COMMIT;
GO
