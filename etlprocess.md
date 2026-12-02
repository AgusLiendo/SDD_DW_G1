# ETL de ventas de Easa con KNIME

## Etapa 1. Instalación y conexión a las bases

En esta etapa se prepara un workflow local en **KNIME Analytics Platform** y se comprueba que pueda leer las dos bases PostgreSQL. El origen es la base transaccional remota. El destino es el Data Warehouse local, levantado con Docker Compose.

### 1. Instalar KNIME en Windows

1. Abrí la [página oficial de descarga de KNIME](https://www.knime.com/downloads) y elegí **KNIME Analytics Platform** para Windows. El instalador `.exe` es la opción habitual. Si elegís el ZIP, extraelo y abrí `knime.exe`.
2. Al iniciar KNIME, elegí una carpeta local para el **workspace**, que es donde la aplicación guarda tus workflows. Podés usar una carpeta como `Documentos\knime-workspace`.
3. En el explorador lateral, abrí el menú de tres puntos y elegí **Create workflow**. Poné el nombre `ETL Ventas Easa`. [Instalación de KNIME](https://docs.knime.com/ap/latest/analytics_platform_installation_guide/) · [Guía de usuario](https://docs.knime.com/ap/latest/analytics_platform_user_guide/)

### 2. Comprobar el DW local

Abrí Docker Desktop. En PowerShell, desde la carpeta del repositorio que contiene `compose.yaml`, ejecutá:

```powershell
docker compose ps
```

Si el servicio `dw` está `healthy`, podés seguir. Si está detenido, usá `docker compose up -d --wait`. Si es el primer arranque y te falta el archivo `.env`, seguí la [guía de Docker Compose](decisional/README.md#docker-compose).

### 3. Conectar el transaccional y el DW

En el buscador de nodos, buscá **PostgreSQL Connector** y arrastralo dos veces al editor. Identificá un nodo como **Origen OLTP** y el otro como **Destino DW**. Cada nodo tiene su propia configuración. Al seleccionar uno se abre el panel de configuración. [Conectores de base de datos de KNIME](https://docs.knime.com/ap/latest/databases/connect-dedicated)

| Campo de KNIME | Origen OLTP | Destino DW |
| --- | --- | --- |
| Hostname | Host que figura en la URL del proveedor | `127.0.0.1` |
| Port | Puerto informado por el proveedor o `5432` si la URL lo omite | `5433` o el valor de `DW_PORT` en `.env` |
| Database | Nombre de base que figura en la URL | `easa_dw` |
| Username | Usuario del origen, preferentemente de solo lectura | `easa` |
| Password | Contraseña del origen | Valor de `DW_PASSWORD` en `.env` |

**Puerto en la interfaz de KNIME.** En **Hostname** escribí `127.0.0.1` para el DW. Si **Port** no aparece en el panel inicial, bajá hasta **Show advanced settings** y buscá ahí el campo **Port**. Poné `5433`, el puerto que Docker publica en Windows. El `5432` del Compose corresponde al puerto interno del contenedor. [Configuración de conectores](https://docs.knime.com/ap/latest/databases/connect-dedicated)

- Si el proveedor entrega una URL como `postgresql://USUARIO:CLAVE@HOST:PUERTO/BASE?sslmode=require`, usá cada dato en su campo. En **Hostname** va solo `HOST`. El nombre `dw` corresponde al servicio de Docker y `easa_dw` al nombre de la base.
- Aplicá la configuración y ejecutá cada nodo con **Apply and Execute** o **Execute**. Un nodo en verde indica que pudo establecer la conexión.

**Parámetros JDBC de Neon.** En el nodo **DB Transaccional**, abrí **Show advanced settings → JDBC Parameters** y agregá una fila por parámetro. Usá **String** como tipo en ambas filas. Si tu versión muestra **Constant** para un valor fijo, elegí esa opción. Escribí `require` sin comillas ni barras invertidas. Los nombres de variables de entorno del comando de Neon se traducen a estos nombres de JDBC. [Configuración de KNIME](https://docs.knime.com/ap/latest/databases/reference-connector-settings) · [Propiedades del controlador PostgreSQL JDBC](https://jdbc.postgresql.org/documentation/use/)

| Variable del comando de Neon | Name | Value type | Value |
| --- | --- | --- | --- |
| `PGSSLMODE` | `sslmode` | String | `require` |
| `PGCHANNELBINDING` | `channelBinding` | String | `require` |

Después, hacé clic en **Apply and Execute**. Mantené las credenciales fuera de este documento y del repositorio.

### 4. Confirmar ambas conexiones desde KNIME

El **DB Query Reader** del transaccional será la entrada del ETL. El lector del DW es opcional y sirve para verificar que se crearon las tablas antes de cargar. Para probar una conexión, conectá el **cuadrado rojo oscuro** del lado derecho de **PostgreSQL Connector** con el **cuadrado rojo oscuro** del lado izquierdo de **DB Query Reader**. Los círculos rojos de arriba transportan variables. Si solo uniste los círculos, el lector sigue sin conexión de base de datos y no permite aplicar la consulta. Seleccioná el lector, pegá la consulta en el editor SQL y ejecutalo con **Apply and Execute**. Para esta prueba, dejá libre el puerto de salida del lector. Seleccioná el lector ejecutado para ver la tabla de salida en el panel inferior. Cuando el lector devuelva las filas para el ETL, su salida podrá alimentar el siguiente nodo de transformación o validación. Ambas consultas son de solo lectura. [Guía de nodos de base de datos de KNIME](https://docs.knime.com/ap/latest/databases/)

**Lector del transaccional.** Muestra el nombre de la base a la que entraste y comprueba que podés leer `public.venta`. Si la tabla está vacía, `tiene_ventas` devuelve `false`.

```sql
SELECT current_database() AS base,
       EXISTS (SELECT 1 FROM public.venta) AS tiene_ventas
```

**Lector opcional del DW.** Si querés comprobar el esquema desde KNIME, debe mostrar las cinco dimensiones y `th_ventas`.

```sql
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'dw'
  AND table_type = 'BASE TABLE'
ORDER BY table_name
```

**Conexión para la carga.** El conector del DW alimenta la rama de escritura a través de **DB Transaction Start**. El lector opcional del DW sirve para inspeccionar el esquema antes de iniciar la transacción. Consultá el [mapa de scripts y nodos](#mapa-de-scripts-y-nodos).

### Incidentes durante la conexión

#### DW local · El servidor rechazó la zona horaria del cliente

**Síntoma.** Al ejecutar el nodo **DB Decisional**, KNIME registró el siguiente error:

```text
FATAL: invalid value for parameter "TimeZone": "America/Buenos_Aires"
```

**Diagnóstico.** El nodo llegó al servidor local en `127.0.0.1:5433`. Durante el inicio de la conexión, el controlador JDBC envió la zona horaria que Java tenía configurada. La instancia del DW rechazó `America/Buenos_Aires` y reconoce `America/Argentina/Buenos_Aires`. [Código del controlador JDBC de PostgreSQL](https://github.com/pgjdbc/pgjdbc/blob/master/pgjdbc/src/main/java/org/postgresql/core/v3/ConnectionFactoryImpl.java)

**Corrección aplicada.** Se agregó la siguiente opción debajo de `-vmargs` en `knime.ini`, ubicado junto a `knime.exe`. En otra instalación, si ya existe una entrada `-Duser.timezone=`, se reemplaza esa línea. KNIME lee el ajuste cuando se vuelve a iniciar. [Opciones de Java en KNIME](https://docs.knime.com/ap/latest/analytics_platform_user_guide/#java-system-properties)

```text
-Duser.timezone=America/Argentina/Buenos_Aires
```

**Verificación.** Se reprodujo el rechazo con una sesión de prueba en `psql` al enviar la zona anterior como parámetro de inicio. Con la zona corregida, la sesión se abrió y `SHOW TimeZone` devolvió `America/Argentina/Buenos_Aires`. Se verificó también que la opción quedó guardada en `knime.ini`. El equipo confirmó que **DB Decisional** se ejecutó correctamente en KNIME. Queda pendiente ejecutar su **DB Query Reader** para listar las tablas desde el workflow.

#### Transaccional de Neon · Tiempo de espera al abrir la conexión

**Síntoma.** El nodo **DB Transaccional** registró `SocketTimeoutException: Connect timed out`. El intento se agotó al abrir la conexión TCP, antes de autenticar al usuario.

**Diagnóstico.** En una prueba posterior desde Windows, el puerto `5432` respondió por IPv4 y por algunas direcciones IPv6. Una dirección IPv6 agotó el tiempo de espera. La prueba confirmó que el servicio era accesible por varias direcciones, pero quedó sin determinar cuál usó KNIME cuando falló.

**Acción y estado.** Verificar el host y el puerto contra la conexión JDBC de Neon, configurar en **Show advanced settings → JDBC Parameters** los parámetros indicados por el proveedor, incluidos `sslmode` y `channelBinding` según la tabla de esta guía, y reintentar el nodo. El equipo confirmó que **DB Transaccional** quedó en verde al reintentar. Queda pendiente comprobar el acceso a `public.venta` desde el workflow. [Conexiones PostgreSQL de Neon](https://neon.com/docs/connect/connect-from-any-app) · [Configuración JDBC en KNIME](https://docs.knime.com/ap/latest/databases/reference-connector-settings)

#### Transaccional de Neon · Sesión cerrada al ejecutar el lector

**Síntoma.** El conector estaba en verde, pero **DB Query Reader** devolvió `Execute failed: This connection has been closed.`

**Diagnóstico.** El registro de KNIME mostró primero un error de entrada/salida con `EOFException` mientras el lector intentaba consultar los esquemas. Después registró que la conexión estaba cerrada. El color verde corresponde a la ejecución previa del conector. El motivo del cierre quedó sin determinar.

**Recuperación.** Hacé clic derecho en **DB Transaccional** y elegí **Reset**. Ejecutá primero **DB Transaccional** y después **DB Query Reader** para repetir la prueba con una sesión nueva. Si en **Show advanced settings → Additional Settings → Connection** aparece **Automatically reconnect to database**, marcá el cuadradito a la izquierda del texto. Es una casilla opcional. Conservá los otros valores, aplicá los cambios y ejecutá el conector y el lector en ese orden. Si la casilla no aparece, usá la recuperación manual con **Reset** y volvé a ejecutar ambos nodos. [Ejecución y restablecimiento de nodos](https://docs.knime.com/ap/latest/analytics_platform_user_guide/) · [Ajustes del conector](https://docs.knime.com/ap/latest/databases/reference-connector-settings#connection)

### Registro de verificación

- **DW local.** El servicio `dw` respondió en `127.0.0.1:5433` y se verificaron las seis tablas con `psql`.
- **En KNIME.** El equipo confirmó el 24 de noviembre de 2026 que ambos nodos **PostgreSQL Connector** quedaron en verde. Esto confirma que se establecieron las conexiones. El equipo informó que el **DB Query Reader** del origen se ejecutó correctamente, lo que confirma que el usuario de KNIME puede consultar `public.venta`. La consulta devuelve una fila con `base` y `tiene_ventas`. El valor observado de `tiene_ventas` queda por registrar. La verificación del esquema del DW desde KNIME es opcional.

### Guardar y compartir el workflow

1. Guardá el workflow local con **Save**. Para compartirlo sin modificar tu versión de trabajo, buscá el workflow en **Explorer → Local**, hacé clic derecho y elegí **Duplicate**.
2. En la copia, quitá las contraseñas u otros secretos que hayas ingresado directamente en los nodos. Restablecé la copia antes de compartirla para que los resultados guardados de los nodos queden fuera del archivo. [Buenas prácticas de KNIME](https://docs.knime.com/ap/5.8/analytics_platform_best_practices_guide/)
3. Desde **Explorer → Local**, hacé clic derecho sobre la copia y elegí **Export**. Guardá el archivo `.knwf`. Tus compañeros pueden abrir el menú de tres puntos de su espacio local, seleccionar **Import a workflow** y elegir ese archivo. [Guía de usuario de KNIME](https://docs.knime.com/ap/latest/analytics_platform_user_guide/)
4. Para ejecutarlo, cada compañero ingresa sus credenciales de Neon y del DW. Si el destino apunta a `127.0.0.1`, apunta a la computadora donde se ejecuta KNIME. Cada integrante puede levantar su DW con Docker Compose y ajustar el puerto en KNIME si cambió `DW_PORT`. [Guía de Docker Compose](decisional/README.md#docker-compose)

## Etapa 2. Extracción de detalles, transformación mensual y carga

El grano cambia entre etapas. En la extracción, una fila representa **un detalle de venta** y se identifica con `id_detalle`. Varias filas pueden pertenecer a una misma venta. En el DW, una fila representa **mes, sucursal, producto, tipo de cliente y promoción**. Los detalles se agrupan por esas cinco claves antes de escribir `dw.th_ventas`.

### Mapa de scripts y nodos

| Archivo | Nodo | Conexión y función |
| --- | --- | --- |
| [01_extraer_detalles.sql](etl/01_extraer_detalles.sql) | **DB Query Reader** · **Query de extracción** | Lee el origen por **DB Transaccional**. La salida de datos va al **DB Row Inserter**. |
| [02_preparar_entrada.sql](etl/02_preparar_entrada.sql) | **DB SQL Executor** · **Preparar entrada** | Recibe la conexión de **DB Transaction Start** y crea `dw.etl_ventas_detalle`. |
| [03_transformar_ventas.sql](etl/03_transformar_ventas.sql) | **DB SQL Executor** · **Transformar ventas** | Recibe la conexión de **Preparar entrada** y espera al **DB Row Inserter** mediante el puerto de variables. Calcula las ventas mensuales. |
| [03a_preparar_dimensiones.sql](etl/03a_preparar_dimensiones.sql) | **DB SQL Executor** · **Preparar dimensiones** | Recibe la conexión de **Transformar ventas** y prepara las cinco dimensiones. |
| [04_cargar_ventas.sql](etl/04_cargar_ventas.sql) | **DB SQL Executor** · **Cargar ventas** | Recibe la conexión de **Preparar dimensiones** y entrega su salida cuadrada a la primera entrada de **DB Transaction End**. |
| [01_crear_easa_dw.sql](decisional/scripts/01_crear_easa_dw.sql) | Arranque de PostgreSQL en Docker | Crea el esquema cuando se inicializa el volumen del DW. |
| [02_consulta_base_power_bi.sql](decisional/scripts/02_consulta_base_power_bi.sql) | **DB Query Reader** opcional de control | Lee el DW después de **DB Transaction End** mediante su salida de conexión confirmada. También se puede correr desde DataGrip. |

Si vas a reutilizar el workflow después de recrear el DW, hacé **Reset** en los conectores y reemplazá el SQL de los nodos indicados antes de volver a ejecutarlos.

**DB Row Inserter** usa la tabla `dw.etl_ventas_detalle` y recibe los datos de **Query de extracción** y la conexión de **Preparar entrada**. Seleccioná también `tipo_producto` si el nodo conserva la selección anterior. **DB Transaction End** recibe la conexión directa de **DB Transaction Start** en la segunda entrada. [SQL personalizado en KNIME](https://docs.knime.com/ap/latest/databases/custom-sql-query) · [Transacciones en KNIME](https://docs.knime.com/ap/latest/databases/transactions)

### 1. Extraer todos los meses del transaccional

1. Seleccioná **Extraer detalles de venta**, el **DB Query Reader** conectado a **DB Transaccional**. Reemplazá su consulta por el contenido actualizado de [01_extraer_detalles.sql](etl/01_extraer_detalles.sql) y hacé clic en **Apply and Execute**. La consulta lee todo el historial de ventas disponible en el origen.
2. Seleccioná el lector ejecutado y revisá la tabla del panel inferior. Cada `id_detalle` debe aparecer una sola vez. `id_venta` puede repetirse cuando una venta tiene varias líneas. En las filas con promoción, confirmá que `precio_unitario_lista` tenga un valor.
3. Compará la cantidad de filas del lector con `detalles_esperados`. Ejecutá este control en un **DB Query Reader** aparte, también conectado a **DB Transaccional**, para consultar el origen sin las uniones de la extracción.

```sql
SELECT COUNT(*) AS detalles_esperados,
       COUNT(DISTINCT DATE_TRUNC('month', v.fecha_hora)) AS meses_con_datos,
       MIN(v.fecha_hora::date) AS primera_venta,
       MAX(v.fecha_hora::date) AS ultima_venta
FROM public.detalle_venta AS dv
JOIN public.venta AS v ON v.id = dv.venta_id
```

Si los conteos difieren, revisá la salida y el control. Si se registraron ventas entre las dos consultas, volvé a ejecutar ambas. Durante esta etapa, dejá libre la salida del lector. Al iniciar la transformación, seguí el paso 2.

**Resultado observado en KNIME.** En el workflow conectado a Neon, el lector de extracción quedó en verde y mostró 17.208 filas en la extracción original, que tenía 14 columnas. Con `tipo_producto`, el lector actualizado devuelve 15 columnas. En la vista previa, la venta con `id_venta = 1` aparece en tres filas con distintos `id_detalle`, como corresponde a la extracción por línea de venta. El conteo de meses y la comparación con el lector de control se pueden comprobar por separado.

#### Dónde quedan los datos extraídos

El **DB Query Reader** ejecuta el SQL en Neon y devuelve las filas como una tabla de KNIME. Seleccioná **Extraer detalles de venta** para ver esa tabla en el panel inferior. La tabla queda disponible en el puerto de salida del lector, con una fila por detalle. El lector solo ejecuta la consulta de lectura. No crea un CSV ni escribe en PostgreSQL decisional. Si guardás el workflow con el nodo ejecutado, KNIME también puede guardar sus resultados en el workspace. [DB Query Reader](https://docs.knime.com/ap/latest/databases/custom-sql-query) · [Resultados guardados en KNIME](https://docs.knime.com/ap/latest/analytics_platform_user_guide/#node-reset-and-workflow-execution)

El lector de control solo sirve para verificar la extracción. `meses_con_datos` cuenta los meses que tienen al menos un detalle de venta, aunque falten meses intermedios. Si también necesitás saber **cuáles** son y cuántos detalles tiene cada uno, podés ejecutar esta consulta en ese lector de control:

```sql
SELECT DATE_TRUNC('month', v.fecha_hora)::date AS inicio_mes,
       COUNT(*) AS detalles
FROM public.detalle_venta AS dv
JOIN public.venta AS v ON v.id = dv.venta_id
GROUP BY inicio_mes
ORDER BY inicio_mes
```

Cada fila del control representa un mes con ventas. La salida que se conserva para la transformación es la de **Extraer detalles de venta**, que trae cantidades, fechas y precios por línea. Dejá esa salida sin conectar mientras se valida la extracción.

#### Cómo leer la consulta de extracción

1. **Detalle y dimensiones.** `FROM detalle_venta` arranca con una fila por línea de venta. `JOIN venta` aporta el número de venta y la fecha. El producto y la sucursal salen de `producto_sucursal` y el tipo de cliente viene de `cliente`. El nombre del tipo de producto sale del catálogo `tipo_producto` mediante `producto.tipo_producto_id`. La extracción incluye todos los detalles vinculados a una venta.
2. **Promoción opcional.** `LEFT JOIN promocion` conserva los detalles sin promoción y deja vacío su ID. La transformación asigna después el valor `SinPromocion`.
3. **Precio final y precio de lista.** El generador primero busca en `precio_producto` la tarifa vigente para el producto, el tipo de cliente y la fecha. Luego calcula `v_precio_final = round(v_precio * (1 - v_descuento / 100), 4)` y guarda ese valor en `detalle_venta.precio_unitario_historico`. Si el precio de lista era 100 y la promoción daba 20 %, guarda 80 por unidad. La extracción devuelve ese 80 como `precio_unitario_final` y busca el 100 en el histórico para devolverlo como `precio_unitario_lista`. [Generador transaccional](transaccional/scripts/03_poblar_easa_simulado.sql#L490)
4. **Un solo precio por detalle.** El `LEFT JOIN LATERAL` hace esa búsqueda para cada línea. El filtro exige que la fecha esté dentro de la vigencia, y `ORDER BY fecha_desde DESC LIMIT 1` toma la tarifa con el inicio más reciente si hay vigencias superpuestas. Si falta el precio, la línea sigue en la salida y el campo queda vacío para poder detectar el problema.

El estado se había usado para filtrar por el proceso de ventas. Como el alcance es extraer todos los detalles que pertenecen a una venta, `detalle_venta.venta_id` y su unión con `venta` ya identifican qué registros entran. Se quitó la unión con `estado` y su filtro tanto en la extracción como en los controles. `ORDER BY dv.id` ordena el resultado por identificador del detalle para facilitar la revisión en KNIME. [Esquema transaccional](transaccional/scripts/easa_oltp_schema.sql#L316)

#### Qué hacía `WITH periodo` en la prueba inicial

La versión piloto definía un resultado auxiliar, llamado CTE, de una fila y una columna:

```sql
WITH periodo (inicio) AS (
    VALUES (DATE '2026-10-01')
)
```

`CROSS JOIN periodo` hacía esa fecha accesible a cada fila candidata. Como `periodo` tenía una sola fila, el cruce conservaba la cantidad de detalles. El filtro comparaba `venta.fecha_hora` con `periodo.inicio` y con `periodo.inicio + INTERVAL '1 month'`. Eso incluía desde el 1 de octubre hasta justo antes del 1 de noviembre, abarcando todas las horas del último día.

Se usó un mes para poder revisar una muestra manejable. El lector actual ya trae todos los meses en una sola ejecución. Se quitaron el CTE, su cruce y el filtro de fechas. En una prueba aislada con el generador del repositorio, el lector extrajo 17.208 detalles repartidos en 46 meses. Para confirmar el resultado de Neon, usá el conteo de control en esa misma base.

### 2. Transformar los detalles

El SQL [03_transformar_ventas.sql](etl/03_transformar_ventas.sql) recupera los decimales como `NUMERIC` en PostgreSQL. Se trasladan como texto desde el lector hasta la tabla de entrada para conservar los decimales durante el paso por KNIME. Después se aplican estas reglas:

| Campo | Regla |
| --- | --- |
| `id_tiempo` | Se toma el año y el mes de la fecha de venta en formato `AAAAMM`, por ejemplo `202610`. |
| `id_promocion` | Si el detalle tiene promoción, se conserva su ID. Si viene vacío, se usa el ID reservado `0`, que corresponde a `SinPromocion` en el DW. |
| `cantidad_unidades` | Se suman las cantidades de los detalles del grupo, incluidos los decimales de los productos vendidos por peso. |
| `monto_total` | Se suma el subtotal de cada detalle, calculado como cantidad por precio unitario final y redondeado a dos decimales. El generador usa ese redondeo al totalizar una venta. |
| `monto_total_descuento` | Para cada línea promocionada, se resta el subtotal final del subtotal a precio de lista. Ambos subtotales están redondeados a centavos. Se acumula la diferencia positiva. Las líneas sin promoción aportan cero. Si falta el precio de lista de una línea promocionada, la carga se detiene. |

Por ejemplo, un detalle de tres unidades con precio de lista de 100 y precio final de 80 suma 3 unidades, 240 de venta y 60 de descuento.

#### Cómo calcula los importes `03_transformar_ventas.sql`

1. **Calcula los subtotales de cada línea.** El bloque `WITH subtotales` lee `dw.etl_ventas_detalle`. Convierte cantidad y precios a `NUMERIC` y multiplica la cantidad por cada precio. `importe_venta` usa el precio unitario final registrado en el detalle, con el descuento ya aplicado cuando hubo promoción. `importe_lista` usa el precio de lista vigente que se recuperó en la extracción. Ambos subtotales se redondean a dos decimales por línea, como hace el transaccional para totalizar la venta.
2. **Calcula cuánto se descontó.** Una línea sin promoción recibe el ID `0` con `COALESCE` y aporta cero al descuento. Para una línea promocionada, `GREATEST(importe_lista - importe_venta, 0)` toma la diferencia entre subtotales, con piso de cero. Si a alguna línea promocionada le falta el precio de lista, `BOOL_OR` detecta ese caso y el descuento del grupo queda en `NULL` para que aparezca en el control `grupos_sin_precio`.
3. **Agrupa las medidas.** El `GROUP BY` junta los detalles que comparten mes, sucursal, producto, tipo de cliente y promoción. `SUM(importe_venta)` da el **total vendido al precio final**, con el descuento ya aplicado. La suma de las diferencias da el **descuento otorgado**. Además, se suman las cantidades. El resultado se guarda en la tabla temporal `pg_temp.etl_ventas_mes` y se elimina al confirmar la transacción por `ON COMMIT DROP`.

Por ejemplo, dos detalles del mismo grupo tienen el mismo precio de lista de 100 y el mismo precio final de 80:

| Detalle | Cantidad | Subtotal a precio de lista | Subtotal al precio final | Descuento |
| --- | ---: | ---: | ---: | ---: |
| 1 | 3 | 300 | 240 | 60 |
| 2 | 2 | 200 | 160 | 40 |
| Fila mensual resultante | 5 | 500 | **400** | **100** |

La fila de hechos guarda `monto_total = 400` y `monto_total_descuento = 100`. El subtotal a precio de lista se usa como parte del cálculo. El monto vendido se obtiene del detalle de venta. El importe efectivamente cobrado es una medida distinta.

#### Cómo prepara las dimensiones `03a_preparar_dimensiones.sql`

El bloque `DO ... BEGIN ... END` reúne las instrucciones en una sentencia para **DB SQL Executor**. Cada `CREATE TEMP VIEW` define una consulta con nombre que podés abrir con un **DB Query Reader** en la misma sesión. Las vistas muestran las filas que después se cargarán en las dimensiones definitivas.

| Vista temporal | De dónde salen sus filas |
| --- | --- |
| `etl_dim_tiempo` | Lee los meses de `etl_ventas_mes`. `SELECT DISTINCT` deja un registro por mes. Para `202610`, la división entera por 100 da `2026` y el resto de dividir por 100 da `10`. Ese `10` busca `Octubre` en la lista de los doce meses. |
| `etl_dim_sucursal` | Lee las parejas ID y nombre de sucursal en la tabla de detalles. `DISTINCT` quita las repeticiones cuando la misma sucursal aparece en muchas ventas. |
| `etl_dim_producto` | Conserva una fila por producto con su ID, nombre y `tipo_producto` traído del catálogo transaccional. |
| `etl_dim_tipo_cliente` | Aplica el mismo criterio con ID y nombre del tipo de cliente. |
| `etl_dim_promocion` | Conserva las parejas ID y nombre de las promociones que aparecen en los detalles. `WHERE id_promocion IS NOT NULL` toma las promociones identificadas y `UNION ALL` agrega una sola fila `(0, 'SinPromocion')`. Esa clave coincide con el `0` que recibió cada detalle sin promoción en la transformación de ventas. |

#### Qué hace cada nodo

| Nodo | Qué hace en este flujo |
| --- | --- |
| **DB Query Reader** | Ejecuta una consulta que devuelve filas. **Query de extracción** es el nombre que ya tiene tu lector conectado a **DB Transaccional**. Cuando la guía dice **Extraer detalles de venta**, se refiere a ese mismo nodo. Su triángulo negro entrega la tabla de detalles en KNIME. |
| **DB Transaction Start** | Abre una transacción en **DB Decisional**. Las operaciones que usan su conexión quedan pendientes hasta que se confirman. Para la prueba de transformación, cerrar la sesión revierte la tabla de entrada y los cambios provisionales. |
| **DB SQL Executor** | Ejecuta instrucciones SQL en la base conectada y entrega la misma conexión al siguiente nodo. Acá lo usamos para crear la tabla de entrada, calcular los hechos mensuales y preparar las vistas de dimensiones. Un **DB Query Reader** sirve para ver las filas resultantes. |
| **DB Row Inserter** | Recibe la tabla de KNIME por su entrada de datos y una conexión PostgreSQL por su entrada cuadrada. Inserta esas filas en una tabla que ya existe. Acá escribe los detalles en `dw.etl_ventas_detalle`, la tabla de trabajo que se crea en la transacción. |

[Lectores y ejecutores SQL](https://docs.knime.com/ap/latest/databases/custom-sql-query) · [Inserción de filas](https://docs.knime.com/ap/latest/databases/insert-update-merge) · [Transacciones](https://docs.knime.com/ap/latest/databases/transactions)

#### Transformar y revisar sin cargar en las tablas finales

Las cinco tablas `dw.dim_tiempo`, `dw.dim_sucursal`, `dw.dim_producto`, `dw.dim_tipo_cliente` y `dw.dim_promocion` ya se crean cuando se inicializa el DW. En esta etapa se preparan sus **filas** a partir de las ventas extraídas. Por cada dimensión se conserva una fila por clave, con su nombre. Producto también conserva el tipo vigente, que se agregó para que los informes puedan resumir un catálogo amplio por categorías. [Decisión de diseño](decisional/README.md#problema-detectado-y-ajuste-del-modelo) Tiempo usa una fila por mes con ventas. Promoción también incluye el miembro `0 — SinPromocion`.

La tabla de trabajo `dw.etl_ventas_detalle` recibe una copia de la salida de **Query de extracción**, con una fila por detalle. Se usa para que PostgreSQL pueda transformar ese mismo lote y calcular importes con `NUMERIC`. Es una tabla normal creada dentro de la transacción de prueba. Al hacer **Reset** en **DB Decisional**, se cierra la sesión y se revierte su creación.

`pg_temp.etl_ventas_mes` contiene las filas agrupadas. Las cinco vistas `pg_temp.etl_dim_*` muestran las filas preparadas para cada dimensión. Son resultados de trabajo de esa sesión. La carga definitiva escribirá en las seis tablas que ya creó el esquema del DW.

1. Agregá **DB Transaction Start** y conectá su entrada al **cuadrado** de **DB Decisional**. Después conectá la salida cuadrada de **DB Transaction Start** a un **DB SQL Executor**. Poné el nombre **Preparar entrada**, pegá [02_preparar_entrada.sql](etl/02_preparar_entrada.sql) en su editor y ejecutalo para crear la tabla de trabajo.
2. Agregá **DB Row Inserter**. Conectá el **triángulo negro** de **Query de extracción** a su entrada de datos y el **cuadrado** de **Preparar entrada** a su entrada de base de datos. Configurá esquema `dw`, tabla `etl_ventas_detalle` y todas las columnas, incluida `tipo_producto`. En el panel de **DB Row Inserter**, buscá **If a database error occurs** y elegí **Fail**. Con esta opción un error de inserción detiene el nodo y la transformación espera a que corrijas el problema. Elegí **Apply and Execute**. [Configuración de DB Row Inserter](https://docs.knime.com/ap/latest/databases/insert-update-merge)
3. Agregá un **DB SQL Executor** llamado **Transformar ventas**. Hacé dos conexiones independientes hacia ese nodo. Arrastrá el **cuadrado derecho de Preparar entrada** al **cuadrado izquierdo de Transformar ventas** para pasarle la sesión del DW. Después arrastrá el **círculo rojo superior derecho de DB Row Inserter** al **círculo rojo superior izquierdo de Transformar ventas**. Pasá el mouse sobre los nodos para ver los círculos. El segundo cable marca el orden de ejecución. Los detalles ya están en `dw.etl_ventas_detalle`, y **Transformar ventas** espera a que termine el inserter para leerlos. Pegá [03_transformar_ventas.sql](etl/03_transformar_ventas.sql) y ejecutalo. Crea la tabla temporal `etl_ventas_mes` con las medidas agrupadas. [Puertos de variables en KNIME](https://docs.knime.com/build/flow-variables#pass-flow-variables-to-downstream-nodes)
4. Conectá el cuadrado de **Transformar ventas** a otro **DB SQL Executor** llamado **Preparar dimensiones**. Pegá [03a_preparar_dimensiones.sql](etl/03a_preparar_dimensiones.sql) y ejecutalo. El bloque SQL es una sola sentencia. Si aparece **Support multiple SQL statements**, dejalo desactivado. Se crean cinco vistas temporales, una con las columnas de cada dimensión.
5. Conectá uno o más **DB Query Reader** al cuadrado de **Preparar dimensiones** y revisá las salidas en el mismo workflow. Usá las consultas siguientes como ejemplos. [Lectores y ejecutores SQL](https://docs.knime.com/ap/latest/databases/custom-sql-query)
6. Cuando termines de revisar, guardá los conteos o la captura que necesites para el informe. Si vas a detenerte después de la prueba, hacé **Reset** en **DB Decisional** para cerrar la sesión, revertir la transacción y limpiar las salidas temporales. Si vas a cargar ahora, mantené la sesión abierta y seguí el paso 3. [Ciclo de vida de una sesión de KNIME](https://docs.knime.com/ap/latest/databases/explanation-ports-sessions)

**Estado observado en KNIME.** En la captura, **Query de extracción**, **DB Transaction Start** y **Preparar entrada** están en verde. **DB Row Inserter**, **Transformar ventas** y **Preparar dimensiones** están en amarillo. Ejecutalos en ese orden y verificá que cada uno quede en verde antes de seguir. Después conectá los lectores de control a la salida cuadrada de **Preparar dimensiones**. Revisá que `grupos_sin_precio` sea cero en cada mes y que la vista de promociones incluya `0 — SinPromocion`.


**Hechos mensuales de prueba.** La primera consulta lista un resumen por mes y permite detectar grupos a los que les falta un precio de lista.

```sql
SELECT id_tiempo,
       COUNT(*) AS filas_mensuales,
       COUNT(*) FILTER (WHERE monto_total_descuento IS NULL) AS grupos_sin_precio
FROM pg_temp.etl_ventas_mes
GROUP BY id_tiempo
ORDER BY id_tiempo
```

**Dimensiones de prueba.** Usá esta consulta para ver las promociones preparadas y verificar el miembro especial. Las demás vistas son `pg_temp.etl_dim_tiempo`, `pg_temp.etl_dim_sucursal`, `pg_temp.etl_dim_producto` y `pg_temp.etl_dim_tipo_cliente`.

```sql
SELECT *
FROM pg_temp.etl_dim_promocion
ORDER BY id_promocion
```

**Verificación local.** Probé los SQL en PostgreSQL con cuatro detalles de dos meses. Se obtuvieron dos filas de hechos, las cinco vistas devolvieron sus filas, incluida `SinPromocion`. La reversión dejó el DW de prueba vacío. El equipo confirmó que las dimensiones se visualizaron correctamente en KNIME.


### 3. Cargar las tablas finales

El equipo revisó las dimensiones en KNIME. Para usar esas mismas vistas, mantené la transacción abierta. Si ya hiciste **Reset** en **DB Decisional**, volvé a ejecutar la rama hasta **Preparar dimensiones**.

1. Agregá un **DB SQL Executor**, nombralo **Cargar ventas** y conectá su entrada cuadrada a la salida cuadrada de **Preparar dimensiones**. Pegá [04_cargar_ventas.sql](etl/04_cargar_ventas.sql), dejá **Support multiple SQL statements** desactivado y ejecutá el nodo.
2. Agregá **DB Transaction End**. Conectá el cuadrado de **Cargar ventas** a la **primera entrada** y el cuadrado de **DB Transaction Start** directamente a la **segunda entrada**.
3. Cuando **Cargar ventas** quede en verde, ejecutá **DB Transaction End** para confirmar la transacción. Si la carga falla, cerrá la rama de prueba con **Reset** en **DB Decisional** y revisá el error antes de repetirla. [Nodos de transacción de KNIME](https://docs.knime.com/ap/latest/databases/transactions)

#### Configurar el bloque SQL en KNIME

Seleccioná **Cargar ventas** y hacé clic en el ícono de expandir, arriba a la derecha del editor SQL. En el panel de configuración de la vista ampliada, buscá **Support multiple SQL statements** y dejá la casilla desmarcada. Todo el archivo se envía como una única sentencia PostgreSQL, delimitada por `DO $cargar$` y `$cargar$`. PostgreSQL interpreta los puntos y coma dentro del bloque. [Editor SQL de KNIME](https://docs.knime.com/ap/latest/databases/custom-sql-query)

En la captura, **Cargar ventas** está conectado a la entrada superior de **DB Transaction End** y **DB Transaction Start** a la entrada inferior. Ambos nodos de carga y cierre están en amarillo, pendientes de ejecución. Ejecutá **Cargar ventas** primero y después **DB Transaction End**. [Nodos de transacción de KNIME](https://docs.knime.com/ap/latest/databases/transactions)


#### Qué hace `04_cargar_ventas.sql`

1. **Valida el lote.** Si la tabla de hechos preparada está vacía o contiene un grupo con descuento en `NULL` por falta de precio de lista, genera un error antes de modificar el DW.
2. **Protege la actualización.** Bloquea `dw.th_ventas` para que otra carga no escriba en paralelo mientras se procesan estos datos.
3. **Carga las dimensiones primero.** Lee las cinco vistas temporales que creó **Preparar dimensiones**. Inserta las claves nuevas y actualiza los nombres de sucursales, productos, tipos de cliente y promociones que ya existen. También actualiza `dim_producto.tipo_producto`, por lo que las ventas anteriores de un producto reclasificado se agrupan con su tipo vigente. En Tiempo conserva las filas existentes. La vista de promociones trae el miembro `0 — SinPromocion`. Se cargan primero las dimensiones porque las filas de ventas referencian sus claves.
4. **Reemplaza los hechos de los meses presentes.** Borra de `dw.th_ventas` las filas de los meses incluidos y vuelve a insertar los resultados de `pg_temp.etl_ventas_mes`. Cada mes del lote debe venir completo. Repetir el mismo lote conserva los resultados y los meses ausentes del lote conservan sus filas existentes.
5. **Limpia los objetos de trabajo.** Elimina las cinco vistas y la tabla de entrada. La tabla mensual temporal se elimina al confirmar la transacción. Los cambios se hacen visibles desde otras conexiones cuando **DB Transaction End** confirma la carga.


### 4. Verificar la carga confirmada

Después de ejecutar **DB Transaction End**, podés verificar directamente en DataGrip. Abrí una consola SQL de `easa_dw` en `127.0.0.1:5433` o el puerto que configuraste para el DW. Estas consultas leen las tablas del esquema `dw`. Como alternativa, podés ejecutarlas en un **DB Query Reader** conectado a **DB Transaction End**.

**Resumen del histórico cargado**

```sql
SELECT COUNT(DISTINCT id_tiempo) AS meses_cargados,
       COUNT(*) AS filas_de_hechos,
       MIN(id_tiempo) AS primer_mes,
       MAX(id_tiempo) AS ultimo_mes,
       SUM(cantidad_unidades) AS unidades,
       SUM(monto_total) AS monto_total,
       SUM(monto_total_descuento) AS descuentos
FROM dw.th_ventas
```

Compará `meses_cargados` con el resultado del control del origen. La cantidad de detalles del lector y las filas de hechos se miden a distinto nivel. Para corroborar los importes, podés agrupar por `id_tiempo` y comparar con la suma de los subtotales de cada mes en el origen.

**Miembro de promoción para líneas sin promoción**

```sql
SELECT id_promocion, nombre_promocion
FROM dw.dim_promocion
WHERE id_promocion = 0
```

**Prueba en PostgreSQL.** Con el conjunto simulado del repositorio, los 17.208 detalles produjeron 8.759 filas de hechos de 46 meses. Las cantidades y los montos de venta coincidieron para cada mes. La recarga conservó los totales, se verificó `SinPromocion` y el esquema final quedó con seis tablas. Al simular precios de lista faltantes, el error preservó la carga anterior. 

**Revisión del esquema actualizado.** En un PostgreSQL 17 aislado, la extracción del conjunto simulado devolvió 17.208 detalles y la carga generó 8.759 filas de hechos de 46 meses. La agrupación por tipo de producto y tipo de cliente conservó el monto total. Se cambió el nombre de una categoría en el catálogo de prueba y se recargó el DW. La dimensión mostró el nombre actualizado y los totales, descuentos y cantidad de filas se conservaron.

**Carga inicial del grupo verificada en PostgreSQL.** El 24 de noviembre de 2026 se consultó `easa_dw` desde una sesión independiente después de la ejecución en KNIME. `dw.th_ventas` tenía **8.759 filas de hechos de 46 meses**, de `202301` a `202610`. Sumaba **87.356,259 unidades**, un importe de venta de **154.713.965,39** y descuentos por **2.125.345,14**. Se verificaron también las cinco dimensiones y el miembro `0 — SinPromocion`. La tabla de entrada ya se había retirado.

**Cómo interpretar el puerto rojo de DB Transaction End.** El mensaje `Failed transaction — Inactive Port Object` corresponde a la salida reservada para una reversión. Tras una confirmación, esa salida queda inactiva y el nodo puede verse en verde con una cruz en ese puerto. La salida cuadrada de base de datos permite agregar un lector. Para comprobar que los cambios quedaron guardados, consultá las tablas finales desde otra sesión como en el ejemplo anterior. [Transacciones en KNIME](https://docs.knime.com/ap/latest/databases/transactions)


### Organizar el workflow por etapas

Hacé clic derecho en un espacio libre del lienzo y elegí **New workflow annotation**. Hacé doble clic en la caja para escribir el título y elegí un color de borde. Si lo necesitás, usá `T` para entrar al modo de anotación. Ubicá una caja cerca de los nodos de cada etapa:

- **Extracción** junto a **DB Transaccional** y **Query de extracción**.
- **Transformación** junto a **Preparar entrada**, **DB Row Inserter**, **Transformar ventas** y **Preparar dimensiones**.
- **Carga** junto a **Cargar ventas** y **DB Transaction End**.

Las cajas sirven como rótulos en el lienzo. [Anotaciones de workflows en KNIME](https://docs.knime.com/ap/latest/analytics_platform_user_guide/#comments-and-annotations)

