# Análisis de ventas de Easa en Power BI

Power BI Desktop se conecta a `easa_dw` después de que KNIME confirma la carga. Para preparar el entorno, seguí la [guía de Docker Compose](README.md#docker-compose) y el [mapa de scripts y nodos de KNIME](../etlprocess.md#mapa-de-scripts-y-nodos).

## Conectar el Data Warehouse

1. En Power BI Desktop, elegí **Inicio → Obtener datos → Base de datos PostgreSQL**.
2. En **Servidor**, escribí `127.0.0.1:5433`. Si cambiaste `DW_PORT`, usá ese puerto. En **Base de datos**, escribí `easa_dw`.
3. Elegí **Importar** e ingresá el usuario `easa` y la contraseña definida en `DW_PASSWORD`.
4. En el navegador, seleccioná `dw.th_ventas` y las cinco dimensiones del esquema `dw`, y cargalas. [Conector PostgreSQL de Power Query](https://learn.microsoft.com/es-es/power-query/connectors/postgresql) · [Formato de servidor y puerto](https://learn.microsoft.com/es-es/powerquery-m/postgresql-database)

## Revisar las relaciones

En la vista **Modelo**, verificá que las relaciones estén activas, con cardinalidad **uno a varios (1:*)** y filtro en una sola dirección desde cada dimensión hacia `th_ventas`.

| Columna de la dimensión (lado 1) | Columna de `th_ventas` (lado *) |
| --- | --- |
| `dim_tiempo.id_mes_anio` | `id_tiempo` |
| `dim_sucursal.id_sucursal` | `id_sucursal` |
| `dim_producto.id_producto` | `id_producto` |
| `dim_tipo_cliente.id_tipo_cliente` | `id_tipo_cliente` |
| `dim_promocion.id_promocion` | `id_promocion` |

[Relaciones en Power BI Desktop](https://learn.microsoft.com/es-es/power-bi/transform-model/desktop-create-and-manage-relationships)

## Ventas por tipo de producto y tipo de cliente

La primera implementación mostraba el detalle por producto y se volvía difícil de leer a medida que crecía el catálogo. El atributo `tipo_producto` permite empezar por los totales de cada categoría y abrir el detalle cuando hace falta. [Decisión de diseño](README.md#problema-detectado-y-ajuste-del-modelo)

1. Agregá una visualización **Matriz**. En **Filas**, poné `dim_producto.tipo_producto` y, debajo, `dim_producto.nombre_producto` para poder desplegar el detalle.
2. En **Columnas**, poné `dim_tipo_cliente.nombre_tipo_cliente`.
3. En **Valores**, agregá la suma de `th_ventas.monto_total` y la suma de `th_ventas.cantidad_unidades`. Si querés comparar descuentos, agregá la suma de `th_ventas.monto_total_descuento`.
4. Agregá segmentadores de mes o sucursal según el análisis. Para ordenar los meses cronológicamente o usar un filtro relativo, podés crear una columna de fecha de inicio de mes en `dim_tiempo` a partir de `id_mes_anio`.

El porcentaje de unidades en promoción se calcula como medida. El numerador suma unidades de ventas con `id_promocion <> 0`, y el denominador suma las unidades totales bajo los filtros activos. En este ejemplo, `th_ventas` es el nombre de la tabla en Power BI.

```dax
Unidades en promoción % =
VAR UnidadesPromocion =
    CALCULATE (
        SUM ( th_ventas[cantidad_unidades] ),
        KEEPFILTERS ( th_ventas[id_promocion] <> 0 )
    )
RETURN
    DIVIDE ( COALESCE ( UnidadesPromocion, 0 ), SUM ( th_ventas[cantidad_unidades] ) )
```

Aplicá formato de porcentaje a la medida. Si la tabla se importó con el nombre `dw.th_ventas`, reemplazá `th_ventas` en la fórmula por `'dw.th_ventas'`.

## Verificar y actualizar

[02_consulta_base_power_bi.sql](scripts/02_consulta_base_power_bi.sql) devuelve una fila por registro mensual de ventas con las etiquetas de las dimensiones, incluida la categoría. Sirve para contrastar los valores del modelo en DataGrip o en un **DB Query Reader** conectado al DW después de confirmar la carga.

Tras cada recarga de KNIME, usá **Inicio → Actualizar** en Power BI Desktop para recuperar los datos importados. Si el informe ya estaba conectado antes de agregar `tipo_producto`, actualizá también el esquema. Si el campo todavía falta, revisá en **Transformar datos** si algún paso selecciona un conjunto fijo de columnas. [Actualización de datos y esquema en Power BI](https://learn.microsoft.com/es-es/power-bi/connect-data/refresh-data)
