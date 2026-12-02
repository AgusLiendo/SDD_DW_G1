DO $cargar$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_temp.etl_ventas_mes) THEN
        RAISE EXCEPTION 'La extracción no contiene detalles de venta para cargar.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_temp.etl_ventas_mes
        WHERE monto_total_descuento IS NULL
    ) THEN
        RAISE EXCEPTION 'Hay detalles promocionados sin precio de lista vigente.';
    END IF;

    LOCK TABLE dw.th_ventas IN SHARE ROW EXCLUSIVE MODE;

    INSERT INTO dw.dim_tiempo (id_mes_anio, anio, nombre_mes)
    SELECT id_mes_anio, anio, nombre_mes FROM pg_temp.etl_dim_tiempo
    ON CONFLICT (id_mes_anio) DO NOTHING;

    INSERT INTO dw.dim_sucursal (id_sucursal, nombre_sucursal)
    SELECT id_sucursal, nombre_sucursal FROM pg_temp.etl_dim_sucursal
    ON CONFLICT (id_sucursal) DO UPDATE SET nombre_sucursal = EXCLUDED.nombre_sucursal;

    INSERT INTO dw.dim_producto (id_producto, nombre_producto, tipo_producto)
    SELECT id_producto, nombre_producto, tipo_producto FROM pg_temp.etl_dim_producto
    ON CONFLICT (id_producto) DO UPDATE
    SET nombre_producto = EXCLUDED.nombre_producto,
        tipo_producto = EXCLUDED.tipo_producto;

    INSERT INTO dw.dim_tipo_cliente (id_tipo_cliente, nombre_tipo_cliente)
    SELECT id_tipo_cliente, nombre_tipo_cliente FROM pg_temp.etl_dim_tipo_cliente
    ON CONFLICT (id_tipo_cliente) DO UPDATE SET nombre_tipo_cliente = EXCLUDED.nombre_tipo_cliente;

    INSERT INTO dw.dim_promocion (id_promocion, nombre_promocion)
    SELECT id_promocion, nombre_promocion FROM pg_temp.etl_dim_promocion
    ON CONFLICT (id_promocion) DO UPDATE SET nombre_promocion = EXCLUDED.nombre_promocion;

    -- Reemplaza los meses completos incluidos en el lote.
    DELETE FROM dw.th_ventas
    WHERE id_tiempo IN (SELECT id_mes_anio FROM pg_temp.etl_dim_tiempo);

    INSERT INTO dw.th_ventas (
        id_tiempo, id_sucursal, id_producto, id_tipo_cliente, id_promocion,
        cantidad_unidades, monto_total, monto_total_descuento
    )
    SELECT id_tiempo, id_sucursal, id_producto, id_tipo_cliente, id_promocion,
           cantidad_unidades, monto_total, monto_total_descuento
    FROM pg_temp.etl_ventas_mes;

    -- Las vistas dependen de las tablas de trabajo de esta transacción.
    DROP VIEW pg_temp.etl_dim_promocion, pg_temp.etl_dim_tipo_cliente,
              pg_temp.etl_dim_producto, pg_temp.etl_dim_sucursal, pg_temp.etl_dim_tiempo;
    DROP TABLE dw.etl_ventas_detalle;
END
$cargar$