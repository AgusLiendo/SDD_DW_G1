# Estructura del Data Warehouse de ventas

El modelo decisional de Easa usa un esquema en estrella en la base PostgreSQL `easa_dw`. El script de creación define el esquema `dw` con una tabla de hechos y cinco dimensiones.

## Modelo físico

| Tabla | Clave primaria | Atributos o medidas |
| --- | --- | --- |
| `dim_tiempo` | `id_mes_anio` | `anio`, `nombre_mes`. La clave tiene formato `AAAAMM`, por ejemplo `202610`. |
| `dim_sucursal` | `id_sucursal` | `nombre_sucursal` |
| `dim_producto` | `id_producto` | `nombre_producto`, `tipo_producto` |
| `dim_tipo_cliente` | `id_tipo_cliente` | `nombre_tipo_cliente` |
| `dim_promocion` | `id_promocion` | `nombre_promocion` |
| `th_ventas` | `id_tiempo`, `id_sucursal`, `id_producto`, `id_tipo_cliente`, `id_promocion` | `cantidad_unidades`, `monto_total`, `monto_total_descuento` |

Cada fila de `th_ventas` representa un mes, una sucursal, un producto, un tipo de cliente y una promoción. Las cinco columnas de la clave primaria referencian sus respectivas dimensiones. En particular, `id_tiempo` referencia a `dim_tiempo.id_mes_anio`.

La cantidad admite decimales porque el transaccional registra productos vendidos por peso. `monto_total` representa el importe de venta y `monto_total_descuento` el importe descontado.

## Problema detectado y ajuste del modelo

La primera implementación permitía analizar las ventas por producto individual. Al revisar los resultados con un catálogo amplio, las consultas devolvían tantas filas que costaba interpretar los totales y detectar patrones de compra. Incorporamos `tipo_producto` para que el cliente pueda resumir montos y cantidades por categoría, comparar categorías entre tipos de cliente, sucursales o períodos, y consultar el detalle de productos cuando lo necesite.

Cada producto tiene un único tipo en el catálogo transaccional. El ETL copia ese nombre a `dim_producto` y la tabla de hechos ya identifica el producto vendido. Así, la agrupación por tipo usa la relación existente. Una dimensión de tipo vinculada directamente a `th_ventas` requeriría registrar otra clave en cada fila y validar que coincida con el tipo asignado al producto. Cuando cambia el tipo de un producto, la recarga actualiza el atributo. Las ventas históricas pasan a agruparse bajo la clasificación vigente.

## Cobertura de las consultas

| Consulta | Medida y agrupación |
| --- | --- |
| Demanda en los últimos 12 meses | Sumar `cantidad_unidades` por producto, sucursal y tipo de cliente. |
| Alcance de promociones en los últimos 3 años | Sumar `monto_total` por promoción, producto y tipo de cliente. |
| Ventas por sucursal y segmento en los últimos 6 meses | Sumar `monto_total` por mes, sucursal y tipo de cliente. Esta sumarizada se obtiene agrupando la tabla de hechos. |
| Descuentos del último año | Sumar `monto_total_descuento` por promoción, producto y tipo de cliente. |
| Ventas por tipo de producto y tipo de cliente | Sumar `monto_total` o `cantidad_unidades` por `dim_producto.tipo_producto` y `dim_tipo_cliente.nombre_tipo_cliente`. |
| Porcentaje de unidades en promoción | Dividir las unidades de ventas con `id_promocion <> 0` por las unidades totales en el contexto de consulta. |

## Docker Compose

El Compose ya está listo para crear la estructura del DW. En un volumen nuevo, el arranque crea las seis tablas vacías. La configuración se toma de `.env`. El puerto `5433` se puede cambiar si está ocupado. Compose levanta PostgreSQL. Para el análisis desde Windows, seguí la [guía de Power BI](power-bi.md).

### Ubicación de los archivos

La raíz del repositorio es la carpeta `SDD_DW_G1` que contiene `compose.yaml`.

```text
SDD_DW_G1/
├── compose.yaml                              # Configuración del DW
├── .env.example                              # Plantilla de configuración local
├── .gitignore                                # Excluye el archivo .env del versionado
└── decisional/
    ├── README.md                             # Modelo dimensional y guía de arranque
    ├── power-bi.md                           # Conexión y análisis en Power BI
    └── scripts/
        ├── 01_crear_easa_dw.sql              # Creación del esquema y sus tablas
        └── 02_consulta_base_power_bi.sql     # Consulta de control para Power BI
```

El archivo `.env` se crea en la raíz, junto a `compose.yaml`. Docker administra el volumen de datos fuera de la carpeta del repositorio.

### Cómo funciona el arranque

1. Compose levanta el servicio `dw` a partir de la imagen oficial `postgres:17`. Descarga la imagen si hace falta.
2. PostgreSQL escucha en el puerto interno `5432`. Compose publica ese puerto en `127.0.0.1:5433` por defecto, para que un cliente como DataGrip pueda conectarse desde esta computadora.
3. En `compose.yaml`, las dos líneas de `volumes` indican qué recurso queda accesible desde el contenedor y en qué ruta. El formato es `origen:destino[:modo]`. A la izquierda está el recurso que Docker va a montar y a la derecha, la ruta donde el contenedor lo verá.

   ```yaml
   volumes:
     - dw_data:/var/lib/postgresql/data
     - ./decisional/scripts/01_crear_easa_dw.sql:/docker-entrypoint-initdb.d/01_crear_easa_dw.sql:ro
   ```

   - **Primera línea, un volumen para guardar datos.** `dw_data` es el nombre del volumen que Docker administra, declarado al final de `compose.yaml`. Dentro del contenedor aparece en `/var/lib/postgresql/data`, la carpeta donde PostgreSQL guarda sus archivos. Los datos quedan en ese volumen cuando se reemplaza el contenedor.
   - **Segunda línea, un archivo para inicializar la base.** `./decisional/scripts/01_crear_easa_dw.sql` es un archivo del repositorio. El `./` indica que la ruta parte de la carpeta que contiene `compose.yaml`. Docker hace que ese archivo esté disponible dentro del contenedor en `/docker-entrypoint-initdb.d/01_crear_easa_dw.sql`. El sufijo `ro` significa que el archivo se monta en modo de solo lectura.

   El montaje deja el archivo disponible. Al arrancar con un volumen vacío, la imagen de PostgreSQL crea el usuario `easa` y la base `easa_dw`, busca los scripts en `/docker-entrypoint-initdb.d/` y ejecuta el SQL dentro de `easa_dw`. Ese SQL crea el esquema `dw` y sus seis tablas. En los siguientes arranques con el mismo volumen, PostgreSQL usa los datos que ya guardó. [Imagen oficial de PostgreSQL](https://hub.docker.com/_/postgres)
4. La comprobación de salud usa `pg_isready` por TCP para detectar cuándo PostgreSQL acepta conexiones. Con `--wait`, Compose espera ese estado antes de devolver el control. La consulta de verificación del paso 4 de la guía confirma que también se crearon las tablas. [Referencia de docker compose up](https://docs.docker.com/reference/cli/docker/compose/up/)

### Paso a paso en PowerShell

1. Abrí Docker Desktop y entrá a la raíz del repositorio. Usá la ruta donde guardaste tu copia de `SDD_DW_G1`.

   ```powershell
   Set-Location -LiteralPath 'C:\ruta\al\repositorio\SDD_DW_G1'
   docker compose version
   ```

2. Si todavía no existe `.env`, copialo desde la plantilla. Abrilo y reemplazá el valor de ejemplo de `DW_PASSWORD` por una contraseña local no vacía. Dejá `DW_PORT=5433` o elegí un puerto libre, como `5434`. Usá el mismo puerto en DataGrip.

   ```powershell
   if (-not (Test-Path -LiteralPath '.env')) {
       Copy-Item -LiteralPath '.env.example' -Destination '.env'
   }
   notepad .env
   ```

3. Validá la configuración y levantá la base en segundo plano.

   ```powershell
   docker compose config --quiet
   docker compose up -d --wait dw
   docker compose ps
   ```

   En `docker compose ps`, el servicio `dw` debería figurar como `healthy`.

4. Verificá las tablas con el cliente `psql` incluido en el contenedor.

   ```powershell
   docker compose exec dw psql -U easa -d easa_dw -c "\dt dw.*"
   ```

   Deben aparecer `dim_tiempo`, `dim_sucursal`, `dim_producto`, `dim_tipo_cliente`, `dim_promocion` y `th_ventas`. En el primer arranque, las seis tablas quedan vacías.

### Conexión desde DataGrip

| Campo | Valor |
| --- | --- |
| Motor | PostgreSQL |
| Host | `127.0.0.1` |
| Puerto | `5433` o el valor de `DW_PORT` |
| Base | `easa_dw` |
| Usuario | `easa` |
| Contraseña | El valor de `DW_PASSWORD` en `.env` |
| Esquema | `dw` |

### Recrear el DW desde cero

Ejecutá estos comandos en PowerShell, desde la carpeta que contiene `compose.yaml`. Esto borra todos los datos del DW local. Si existe el volumen de la instalación anterior de Metabase, también borra sus preguntas y configuraciones.

```powershell
docker compose down --volumes --remove-orphans
if ($LASTEXITCODE -ne 0) { throw 'Falló el apagado del proyecto.' }

$volumenMetabase = docker volume ls --filter 'label=com.docker.compose.project=easa-dw' --filter 'label=com.docker.compose.volume=metabase_db_data' --format '{{.Name}}'
if ($LASTEXITCODE -ne 0) { throw 'No se pudieron listar los volúmenes.' }
if ($volumenMetabase) {
    docker volume rm $volumenMetabase
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo borrar el volumen anterior de Metabase.' }
}

docker compose up -d --wait dw
```

`down --volumes` elimina `dw_data`, declarado en el Compose actual. El volumen de Metabase se busca aparte por las etiquetas de este proyecto porque ya no figura en el Compose. Después del arranque, ejecutá el [ETL en KNIME](../etlprocess.md#mapa-de-scripts-y-nodos) y, una vez confirmada la carga, actualizá el informe en Power BI. [Referencia de docker compose down](https://docs.docker.com/reference/cli/docker/compose/down/)

### Detener, volver a levantar y revisar errores

- `docker compose down` detiene y retira los contenedores del proyecto. El volumen `dw_data` conserva la base. Para volver a usarla, ejecutá `docker compose up -d --wait dw`. [Referencia de docker compose down](https://docs.docker.com/reference/cli/docker/compose/down/)
- El script SQL se ejecuta durante la inicialización del volumen. Si editás el SQL después del primer arranque, el volumen existente conserva el esquema anterior. La contraseña de `easa` también se fija al inicializar el volumen. Para cambiarla en una base ya creada, modificá el rol desde PostgreSQL y actualizá el valor local de `.env`. [Imagen oficial de PostgreSQL](https://hub.docker.com/_/postgres)
- Si falla el arranque o faltan tablas, revisá `docker compose ps -a` y `docker compose logs dw`. Si el error indica que el puerto está ocupado, ajustá `DW_PORT` en `.env` y ejecutá nuevamente `docker compose up -d --wait dw`.
