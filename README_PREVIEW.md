# Trek 01 · Ingeniería de Telemetría — prototipo funcional

Versión base interactiva de las cinco pestañas del diseño Trek 01, en HTML/CSS/JavaScript estático sin dependencias de ejecución. Usa exclusivamente datos ficticios (PPU DEMO, clientes y responsables de prueba), sin acceso a Torre AIO, correo, bases SQL o plataformas de proveedores. No incluye claves, tokens ni endpoints de producción.

## Iniciar
Abre `index.html` en un navegador moderno, o ejecuta desde la carpeta del repositorio `python -m http.server 8000` y entra a `http://localhost:8000`. La carpeta `sql/` contiene el SQL original y no se modifica.

## Recorridos
- Bandeja de alertas: búsqueda, sucursal y severidad, selección de alerta.
- Informes técnicos: edición, vista previa imprimible, guardado simulado de versiones, validación, consulta bloqueada del origen e historial.
- Correo consolidado: vista previa, informe validado y registro idempotente de envío simulado. Las alertas críticas no esperan el informe; no se envía correo real.
- Registro de horómetros: filtros por PPU/contrato, meses de ejemplo, tabla de días 1–31, ficha, corrección manual con preservación del origen, asignación REAL/SB/RT/NC, confirmación y bitácora; contrato cerrado de solo lectura. Los datos faltantes no se imputan como cero. El ingreso es un cálculo ilustrativo por contrato (avance asignado × tarifa ficticia), no EDP ni facturación.
- Alertas de horómetros: umbral de prueba, casos de ejemplo, observaciones, asignación, estado, evidencia de cierre e historial. La configuración del umbral se registra solo en la maqueta; la detección real depende del backend SQL e integraciones. No crea casos en Torre real.
- Exportación de ejemplo: CSV compatible con Excel y vista de impresión del navegador para PDF. En un embed de Figma, descarga/impresión pueden estar restringidas.

Los cambios viven en memoria y se reinician al recargar. Los demás módulos Sento son de navegación visual, no parte de la prueba. Las pantallas adicionales del diseño se representan como controles funcionales en esta versión base; no es una implementación productiva ni un reemplazo de las capas nativas de Figma.

## Pruebas
`node --test tests/model.test.cjs tests/render-smoke.cjs` (sin dependencias; prueban lógica y navegación/render con DOM simulado).
`node tests/browser-smoke.cjs` es la prueba Chromium opcional; requiere Playwright y Chromium instalado. Si es necesario, indicar `CHROMIUM_PATH`. Esta prueba no pudo ejecutarse en el entorno de preparación por ausencia del binario. La vista ejecutable de Figma se debe validar visualmente por separado.

## Flujo de ramas
Este prototipo vive en una rama de prueba. No fusionar en main sin aprobación explícita de la responsable. Crear una rama por cada mejora; no modificar datos reales, ni ejecutar el SQL en producción. No usar la IA de Figma para modificar el código.
