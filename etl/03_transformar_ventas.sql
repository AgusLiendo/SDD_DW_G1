CREATE TEMP TABLE etl_ventas_mes ON COMMIT DROP AS
WITH subtotales AS (
    SELECT
        (EXTRACT(YEAR FROM fecha_venta)::integer * 100
            + EXTRACT(MONTH FROM fecha_venta)::integer) AS id_tiempo,
        fecha_venta,
        id_sucursal,
        id_producto,
        id_tipo_cliente,
        COALESCE(id_promocion, 0) AS id_promocion,
        cantidad::numeric AS cantidad_unidades,
        ROUND(cantidad::numeric * precio_unitario_final::numeric, 2) AS importe_venta,
        ROUND(cantidad::numeric * precio_unitario_lista::numeric, 2) AS importe_lista
    FROM dw.etl_ventas_detalle
)
SELECT
    id_tiempo,
    id_sucursal,
    id_producto,
    id_tipo_cliente,
    id_promocion,
    SUM(cantidad_unidades) AS cantidad_unidades,
    SUM(importe_venta) AS monto_total,
    CASE
        WHEN BOOL_OR(id_promocion <> 0 AND importe_lista IS NULL) THEN NULL
        ELSE SUM(CASE WHEN id_promocion = 0 THEN 0
                      ELSE GREATEST(importe_lista - importe_venta, 0)
                 END)
    END AS monto_total_descuento,
    COUNT(DISTINCT fecha_venta)::smallint AS dias_con_ventas
FROM subtotales
GROUP BY id_tiempo, id_sucursal, id_producto, id_tipo_cliente, id_promocion