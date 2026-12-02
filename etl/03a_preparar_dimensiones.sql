DO $dimensiones$
BEGIN
    CREATE TEMP VIEW etl_dim_tiempo AS
    SELECT DISTINCT
        id_tiempo AS id_mes_anio,
        id_tiempo / 100 AS anio,
        (ARRAY['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
               'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'])[id_tiempo % 100]
            AS nombre_mes
    FROM pg_temp.etl_ventas_mes;

    CREATE TEMP VIEW etl_dim_sucursal AS
    SELECT DISTINCT id_sucursal, nombre_sucursal
    FROM dw.etl_ventas_detalle;

    CREATE TEMP VIEW etl_dim_producto AS
    SELECT DISTINCT id_producto, nombre_producto, tipo_producto
    FROM dw.etl_ventas_detalle;

    CREATE TEMP VIEW etl_dim_tipo_cliente AS
    SELECT DISTINCT id_tipo_cliente, nombre_tipo_cliente
    FROM dw.etl_ventas_detalle;

    CREATE TEMP VIEW etl_dim_promocion AS
    SELECT DISTINCT id_promocion, nombre_promocion
    FROM dw.etl_ventas_detalle
    WHERE id_promocion IS NOT NULL
    UNION ALL
    SELECT 0::bigint, 'SinPromocion'::text;
END
$dimensiones$