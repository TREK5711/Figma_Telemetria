# Telemetría Trek Rental · SQL Server

Implementación base para **SQL Server 2019 o posterior**. Ejecuta los bloques 1 a 3, en orden, en una base de desarrollo vacía con SSMS o sqlcmd. Es una instalación inicial, no una migración de datos existentes. El bloque 4 es una prueba opcional y revierte sus datos. No conectar a producción hasta probar con datos del proveedor y validar el umbral de alertas.

**Alcance:** alertas técnicas, informes versionados, correo consolidado y respuestas, contratos por PPU, horómetros y bitácora de confirmaciones, stand by comercial y casos de Torre. SQL almacena y valida; la aplicación o sus integraciones traen datos, generan PDF/Excel, notifican avisos críticos y envían correo. Torre no se modifica con este despliegue.

**Convenciones:** fechas operativas locales en el día del contrato; marcas de auditoría en UTC. La integración prepara una fila por cada día operativo, incluidos los días sin transmisión, y marca el día cerrado al llegar su corte. El valor inicial diario se deriva del cierre inmediato anterior o del inicial contractual en el primer día. Las horas sin dos lecturas comparables no se imputan. La aplicación llama a los procedimientos, no escribe directamente tablas de auditoría. Valida la identidad del usuario en el servicio que invoca SQL.

1. Modelo y restricciones

Archivo: [`sql/01_modelo_y_restricciones.sql`](sql/01_modelo_y_restricciones.sql)

## 2. Lecturas, bitácora y detección

Archivo: [`sql/02_lecturas_bitacora_y_deteccion.sql`](sql/02_lecturas_bitacora_y_deteccion.sql)

- **CONSERVAR:** cambia solo la clasificación si se indica. **MANUAL:** guarda un ajuste sin modificar la lectura original. **ORIGEN:** retira el ajuste confirmado y vuelve al dato válido de origen. Una clasificación nula conserva la anterior.
- Un día sin API puede tener un ajuste manual calculable y seguir mostrando que la API no transmitió. El stand by comercial inhibe solo los avisos por cero confirmado; no oculta los problemas de transmisión o calidad.
- Publica las lecturas del proveedor mediante una ingesta con permisos acotados. Si esa ingesta actualiza días ya publicados, debe hacerlo bajo el mismo bloqueo por contrato y avanzar su revisión. Usa el mismo identificador de solicitud al reintentar la misma confirmación; no lo reutilices para otro lote.
- La aplicación agenda la detección con la fecha local de corte y muestra la bitácora por confirmación, de más reciente a más antigua. La consulta mensual filtra por contrato, sucursal, cliente y mes; las exportaciones consumen las mismas vistas.

## 3. Casos, contratos e informes

Archivo: [`sql/03_casos_contratos_e_informes.sql`](sql/03_casos_contratos_e_informes.sql)

### Contratos de integración

- **Gestión de horómetro:** la UI llama a `tlm.CrearCasoTorreHorometro` desde la alerta con una observación, no desde el historial diario. Vincula al caso activo de igual contrato y motivo o crea uno; no cambia el estado de una gestión existente. El reintento sobre la misma alerta devuelve el caso vinculado. El cierre con evidencia es un flujo distinto.
- **Stand by comercial:** para abrir, el servicio comprueba que el contrato siga abierto y que el intervalo no se superponga con otro, bajo bloqueo del contrato. Para finalizar, actualiza la fecha final; no elimina la pausa ni cambia la vigencia del contrato.
- **Informe técnico:** ambos ingenieros pueden crear versiones nuevas; la consulta no escribe. Asigna la versión bajo bloqueo de su informe; no alteres el evento original, ni la relación informe–alertas cuando haya una versión validada. Un cambio de severidad frente al máximo de origen exige justificación. Las versiones validadas quedan preservadas.
- **Correo y caso técnico:** guarda la clave de correlación del caso técnico para no duplicarlo. Vincula en `Correo.CasoId` tanto el aviso urgente como el informe posterior. Procesa la cola fuera de SQL, registra cada intento y correlaciona respuestas con el ID del mensaje original; la respuesta no cierra automáticamente el caso. La espera de cierre exige fecha de seguimiento y el cierre exige motivo y evidencia. Responsable y OT se guardan en el caso. Usa claves idempotentes también en el proveedor de correo para evitar reenvíos tras errores de conexión.
- **Permisos antes del despliegue:** separa lectura, ingesta y servicio transaccional; la ingesta no modifica ni borra el origen. No concedas escrituras directas a usuarios de la interfaz. Las integraciones, la autenticación, el almacenamiento de evidencias y los exportadores necesitan infraestructura externa.

## 4. Prueba de aceptación

La prueba siguiente usa datos ficticios, verifica las reglas principales con aserciones y revierte los datos al terminar. Ejecútala en desarrollo después de instalar el esquema. No envía correos.

Archivo: [`sql/04_prueba_aceptacion.sql`](sql/04_prueba_aceptacion.sql)

**Antes de habilitar producción:** prueba correcciones fuera del intervalo, ejecución concurrente, cambios de equipo o reinicio de horómetro, permisos y reintentos reales del proveedor. Este modelo trata el retroceso como no calculable; un reinicio autorizado necesita una política explícita. La ejecución en SQL Server queda pendiente de la instancia de destino.

## Estado de esta versión

Importación de los cuatro bloques T-SQL del documento de diseño Trek 01, sin cambios en el código. No contiene una aplicación web ejecutable, datos de clientes, credenciales ni conexión activa con sistemas Trek. Se requiere una instancia SQL Server de desarrollo para ejecutar y verificar las pruebas. Las mejoras posteriores se trabajarán en ramas separadas antes de integrarse a `main`.
