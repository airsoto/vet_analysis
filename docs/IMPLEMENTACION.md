# Vet Analysis — Primera versión iOS

Proyecto nativo con SwiftUI (tipografía de sistema San Francisco) y Apple Vision para OCR local. Selección de perro/gato y adulto/cachorro; cámara o importación de imagen; indicación roja de desviaciones en la fotografía y botón de resumen.

## Estructura de datos

- `VetAnalysis/Resources/referencias_originales.json`: JSON original aportado sin cambiar.
- `VetAnalysis/Resources/parametros.json`: catálogo indexado de 285 entradas; 140 contienen límites numéricos simples.
- Cada parámetro contiene `causesHigh: []`, `causesLow: []`, `evidence: []` y `aliases: []`, ampliables manualmente.
- Los valores condicionados al contexto, pruebas dinámicas, fluidos y resultados cualitativos se preservan como referencia textual pero quedan **sin clasificación automática**.
- Conservar siempre la unidad del laboratorio. El motor actual no convierte unidades.

## Cómo abrirlo en Xcode

En macOS instalar Xcode 15+ y XcodeGen. Ejecutar `xcodegen generate` en la raíz y abrir `VetAnalysis.xcodeproj`. Configurar el equipo de firma de Apple en Signing & Capabilities y ejecutar en iPhone iOS 17+.

## Limitaciones de esta fase

**Prototipo NO validado clínicamente.** OCR compatible principalmente con filas simples que indican nombre, resultado y unidad en ese orden. No interpreta con fiabilidad tablas complejas, abreviaturas desconocidas, datos extraídos en varias líneas ni unidades omitidas. Puede reconocer mal un resultado numérico; un parámetro sin unidades comprobables o con referencia condicional se etiqueta como no evaluable. La foto conserva superposición roja, no hay realidad aumentada en vídeo en vivo. Tampoco hay interpretación de diagnósticos ni exportación PDF (se comparte resumen de texto).

La base de datos original presenta algunas referencias que requieren revisión científica y ajustes por método/análisis, por ejemplo GGT canina en forma `3,9` y rangos contextuales hormonales, citológicos y urinarios.

## Siguientes hitos

1. Editor de OCR para corregir parámetros, valores, unidades y edad.
2. Parser de tablas por coordenadas y correspondencia segura con las unidades.
3. Fuente de referencia priorizada por analizador/laboratorio (configurable).
4. Vista de cámara en vivo con overlays anclados al documento.
5. Exportación a PDF, reglas diagnósticas revisadas y tests clínicos.
