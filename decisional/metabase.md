# Metabase para el análisis de ventas de Easa

## Qué quedó listo y qué falta

Ya están levantados Metabase y su PostgreSQL interno. Compose creó `metabase_app` para guardar la configuración de Metabase y conservó `easa_dw` con los datos que cargó KNIME. La fuente `Easa DW` ya está conectada y la pregunta de demanda quedó guardada en la interfaz. Los pasos del asistente quedan como referencia para una instalación nueva. Si aparece **Sample Database**, es la base de ejemplo de Metabase.


## Cómo funciona una consulta

1. **El ETL prepara los datos.** KNIME lee las ventas de Neon y carga en `easa_dw` los hechos mensuales y las cinco dimensiones. Por ejemplo, cada fila de `dw.th_ventas` corresponde a una combinación de mes, sucursal, producto, tipo de cliente y promoción.
2. **Metabase arma y envía la consulta.** En el editor visual elegís qué medir, cómo agruparlo y qué filtrar. Si elegís **Sum of cantidad_unidades**, agrupás por producto y filtrás un período, Metabase traduce esas decisiones a SQL y lo ejecuta en PostgreSQL. PostgreSQL devuelve una fila con el total de unidades por producto para el período elegido. En versiones que muestran **View SQL**, ese botón permite ver la consulta generada. [Editor visual de consultas](https://www.metabase.com/docs/latest/questions/query-builder/editor)
3. **Metabase presenta el resultado.** Podés mostrar esas filas como tabla, gráfico de barras o tabla dinámica. Al guardar la consulta con su visualización, creás una **pregunta**. Un **dashboard** reúne preguntas y permite aplicarles filtros comunes. Cada pregunta conserva su consulta, y al ejecutarla Metabase vuelve a consultar los datos del DW, según su configuración de caché. [Preguntas en Metabase](https://www.metabase.com/docs/latest/questions/introduction) · [Dashboards](https://www.metabase.com/docs/latest/dashboards/introduction)

El proyecto aplica **ROLAP** porque el análisis multidimensional se hace con consultas sobre tablas relacionales. En este esquema, el cubo lógico es el conjunto de medidas de ventas que se pueden agrupar por las cinco dimensiones. Cambiar el producto de filtro, elegir otro rango de meses o agrupar por sucursal cambia la consulta a PostgreSQL.


## Servicios y bases del Docker Compose

| Servicio | Función | Acceso |
| --- | --- | --- |
| `dw` | PostgreSQL con los hechos y dimensiones en `easa_dw`. | `dw:5432` para Metabase. Desde Windows, `127.0.0.1:5433` por defecto. |
| `metabase-db` | PostgreSQL con `metabase_app`. Guarda los usuarios, preguntas, dashboards y configuración de Metabase. | Solo dentro del proyecto Docker. |
| `metabase` | Aplicación web Metabase Open Source, fijada a la versión `v0.65.6`. | `http://127.0.0.1:3000` por defecto. |

Docker administra dos volúmenes separados. `dw_data` conserva las tablas y los datos del DW. `metabase_db_data` conserva la configuración de Metabase. Al iniciar por primera vez, PostgreSQL crea `metabase_app` y Metabase inicializa sus tablas internas. Neon sigue siendo el origen del ETL de KNIME. [Base de aplicación de Metabase](https://www.metabase.com/docs/latest/installation-and-operation/configuring-application-database)

## Levantar Metabase en Windows

1. Abrí Docker Desktop y una terminal PowerShell en la raíz del repositorio.
2. Si es una instalación nueva, copiá `.env.example` a `.env` y definí las contraseñas `DW_PASSWORD` y `METABASE_DB_PASSWORD`. Si el DW ya está en uso, conservá su `DW_PASSWORD` y agregá solo la variable de Metabase si falta. `METABASE_PORT` es opcional y por defecto vale `3000`. `METABASE_DB_PASSWORD` es la clave interna entre Metabase y su PostgreSQL.
3. Desde la raíz, ejecutá:

   ```powershell
   docker compose config --quiet
   docker compose up -d --wait
   docker compose ps
   ```

   El primer arranque descarga la imagen y prepara la base interna. Si querés ver el progreso, ejecutá `docker compose logs -f metabase`. [Metabase en Docker](https://www.metabase.com/docs/latest/installation-and-operation/running-metabase-on-docker)

4. Abrí `http://127.0.0.1:3000` en el navegador o usá el puerto que definiste. En el asistente inicial creá el usuario administrador de Metabase con tu correo y la contraseña que elijas. [Asistente inicial](https://www.metabase.com/docs/latest/getting-started/setting-up-metabase)

`docker compose down` detiene los servicios y conserva ambos volúmenes. `docker compose down --volumes` también borra los datos de ambos PostgreSQL. [Referencia de docker compose down](https://docs.docker.com/reference/cli/docker/compose/down/)

## Conectar el DW a Metabase

En el asistente inicial, o desde **Admin → Databases → Add a database**, elegí **PostgreSQL** y completá los campos. [Conexión de Metabase a PostgreSQL](https://www.metabase.com/docs/latest/databases/connections/postgresql)

| Campo | Valor |
| --- | --- |
| Nombre visible | `Easa DW` |
| Host | `dw` |
| Puerto | `5432` |
| Base | `easa_dw` |
| Usuario | `easa` |
| Contraseña | El valor actual de `DW_PASSWORD` en `.env` |
| Schemas | **Only these…**, con el valor `dw`, si elegís sincronizar solo ese esquema |

Metabase se conecta al servicio `dw` por la red de Docker. El puerto `5433` se usa desde Windows. Guardá la conexión y verificá que Metabase encuentre `th_ventas` y las cinco dimensiones. Si todavía no aparecen, abrí **Admin → Databases → Easa DW → Sync database schema**.

## Crear la primera consulta de ventas

### A. Guardar la base para las preguntas

1. Entrá a Metabase después de agregar la fuente **Easa DW**.
2. Hacé clic en **+ New → SQL query**. En el selector de base, elegí **Easa DW**.
3. Copiá todo el contenido de [02_consulta_base_metabase.sql](scripts/02_consulta_base_metabase.sql), pegalo y hacé clic en **Run query**. Deberías ver columnas como `mes`, `producto`, `sucursal`, `tipo_cliente` y `cantidad_unidades`. Esta consulta trae una fila por hecho mensual y agrega los nombres de las dimensiones. Sirve como fuente común para las preguntas de ventas.
4. Hacé clic en **Save**, poné el nombre **Base de ventas mensual** y elegí una colección donde guardar el trabajo del grupo. [Editor SQL](https://www.metabase.com/docs/latest/questions/native-editor/writing-sql)

**Por qué guardamos la consulta base.** Sirve como punto de partida común para las preguntas. Así se definen una sola vez las uniones entre los hechos y las dimensiones. Cada pregunta puede elegir sus propios filtros, medidas y agrupaciones en el editor visual.

- `FROM dw.th_ventas AS f` parte de una fila por mes, sucursal, producto, tipo de cliente y promoción.
- Cada `JOIN` usa la clave de la dimensión para recuperar su nombre. Por ejemplo, `f.id_producto` se une a `p.id_producto` y `p.nombre_producto AS producto` da el texto que se muestra en Metabase. La clave primaria de la dimensión garantiza una coincidencia por fila de hechos.
- `make_date(t.anio, t.id_mes_anio % 100, 1)` convierte un código como `202610` en la fecha `2026-10-01`. Metabase puede usar esa fecha en filtros por mes.
- La consulta conserva las medidas y el nivel de detalle del hecho. El filtro de los doce meses y la suma de unidades se aplican después, en la pregunta de demanda.


### B. Crear la pregunta de demanda

1. Abrí la pregunta guardada **Base de ventas mensual** y elegí **Explore results**. Esto abre el editor visual usando esa consulta como fuente. [Explorar los resultados de una consulta SQL](https://www.metabase.com/docs/latest/questions/native-editor/writing-sql#explore-sql-question-results-using-the-query-builder)
2. En **Filter**, elegí la columna `mes` y configurá los **12 meses completos anteriores**. Para una ejecución en noviembre de 2026, ese intervalo va de noviembre de 2025 a octubre de 2026. [Filtros de fecha](https://www.metabase.com/docs/latest/questions/query-builder/filters#filtering-by-date)
3. En **Summarize**, elegí **Sum of** y el campo `cantidad_unidades`. En **Group by**, agregá los campos de texto `producto`, `sucursal` y `tipo_cliente`. En el DW actual se verificó que los nombres son únicos en esas tres dimensiones. Si en el futuro hay nombres repetidos, agrupá por ID y nombre para distinguirlos. La suma combina las promociones dentro de cada grupo.
4. Hacé clic en **Visualize** y revisá la tabla. Cada fila debe indicar **producto, sucursal, tipo de cliente y cantidad vendida**. Para el período de noviembre de 2025 a octubre de 2026, la consulta equivalente ejecutada en PostgreSQL devolvió **331 combinaciones**.
5. Hacé clic en **Save** y guardá la pregunta como **Demanda por producto, sucursal y tipo de cliente**. Para ver el mismo resultado en una tabla dinámica, elegí **Pivot table**, con producto y sucursal como filas y tipo de cliente como columnas. [Editor visual](https://www.metabase.com/docs/latest/questions/query-builder/editor) · [Tablas dinámicas](https://www.metabase.com/docs/latest/questions/visualizations/pivot-table)

Podés agregar esta pregunta a un dashboard **Ventas Easa**. Cuando haya más preguntas, se pueden asociar filtros del dashboard a los campos de cada tarjeta. [Dashboards en Metabase](https://www.metabase.com/docs/latest/dashboards/introduction)


### Qué representa el cubo de ventas

**Base de ventas mensual** es una pregunta SQL que trae todo el histórico de `dw.th_ventas` con los nombres de sus cinco dimensiones. Conserva una fila por mes, sucursal, producto, tipo de cliente y promoción. En el DW actual la consulta devuelve 8.759 filas.

La **pregunta de demanda** usa esa base para filtrar los 12 meses anteriores, sumar `cantidad_unidades` y agrupar por producto, sucursal y tipo de cliente. Esa operación es análisis multidimensional sobre el modelo relacional de ventas. El proyecto usa **ROLAP** porque la agregación se resuelve mediante una consulta a PostgreSQL. [Definición de ROLAP](https://learn.microsoft.com/en-us/openspecs/sql_server_protocols/ms-ssas/8676f5ce-62d4-4244-a326-634bfed4aba4)

Una tabla normal, un gráfico y una tabla dinámica presentan la pregunta guardada. La tabla dinámica permite ubicar dimensiones en filas y columnas y mostrar sus subtotales. Cambiar la visualización presenta otra vista del mismo análisis. Cambiar el filtro, la medida o las dimensiones cambia la consulta. [Tablas dinámicas en Metabase](https://www.metabase.com/docs/latest/questions/visualizations/pivot-table)

**Verificación en Metabase.** Se encontraron guardadas **Base de ventas mensual** y la pregunta de demanda. La configuración de demanda tiene el filtro de 12 meses sobre `mes`, suma `cantidad_unidades` y agrupa por las tres dimensiones previstas. Su visualización guardada es una tabla. Queda guardar las demás preguntas del proyecto y reunirlas en un dashboard.


### Consultas del proyecto

| Pregunta | Medida | Agrupación y filtros |
| --- | --- | --- |
| Demanda | Suma de `cantidad_unidades` | Producto, sucursal y tipo de cliente. Últimos 12 meses. |
| Alcance de promociones | Suma de `monto_total` | Promoción, producto y tipo de cliente. Últimos 3 años. Filtrar `id_promocion > 0` para analizar las promociones aplicadas. |
| Ventas por sucursal y segmento | Suma de `monto_total` | Mes, sucursal y tipo de cliente. Últimos 6 meses. |
| Descuentos por promoción | Suma de `monto_total_descuento` | Promoción, producto y tipo de cliente. Últimos 12 meses. Filtrar `id_promocion > 0`. |
| Días con ventas | `dias_con_ventas` | Mostrar la medida por mes, sucursal, producto, tipo de cliente y promoción. Si se suman grupos, un día compartido se contaría más de una vez. |

Para la demostración con el conjunto simulado, podés probar intervalos fijos que lleguen hasta octubre de 2026, que es el último mes disponible. Los filtros relativos se calculan cuando se ejecuta cada pregunta.

## Verificación del entorno

- `docker compose ps` mostró los tres servicios en estado `healthy`.
- Metabase respondió con estado `ok` en `/api/health` y el asistente inicial respondió en `/setup`.
- En `metabase_app` se verificó la creación de las tablas internas de preguntas y dashboards. Desde la red interna de Docker se confirmó el acceso a `dw:5432` y sus **8.759 filas de hechos**.
- La consulta base devolvió **8.759 filas de 46 meses**, de enero de 2023 a octubre de 2026.
