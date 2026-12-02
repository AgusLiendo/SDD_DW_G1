-- Extrae el historial completo de ventas con detalle.
SELECT
    dv.id AS id_detalle,
    v.id AS id_venta,
    v.fecha_hora::date AS fecha_venta,
    s.id AS id_sucursal,
    s.nombre AS nombre_sucursal,
    p.id AS id_producto,
    p.nombre AS nombre_producto,
    tp.nombre AS tipo_producto,
    tc.id AS id_tipo_cliente,
    tc.nombre AS nombre_tipo_cliente,
    dv.promocion_id AS id_promocion,
    pr.nombre AS nombre_promocion,
    dv.cantidad::text AS cantidad,
    dv.precio_unitario_historico::text AS precio_unitario_final,
    lista.precio::text AS precio_unitario_lista
FROM public.detalle_venta AS dv
JOIN public.venta AS v ON v.id = dv.venta_id
JOIN public.producto_sucursal AS ps ON ps.id = dv.producto_sucursal_id
JOIN public.producto AS p ON p.id = ps.producto_id
JOIN public.tipo_producto AS tp ON tp.id = p.tipo_producto_id
JOIN public.sucursal AS s ON s.id = ps.sucursal_id
JOIN public.cliente AS c ON c.id = v.cliente_id
JOIN public.tipo_cliente AS tc ON tc.id = c.tipo_cliente_id
LEFT JOIN public.promocion AS pr ON pr.id = dv.promocion_id
LEFT JOIN LATERAL (
    SELECT pp.precio
    FROM public.precio_producto AS pp
    WHERE pp.producto_id = p.id
      AND pp.tipo_cliente_id = tc.id
      AND pp.fecha_desde <= v.fecha_hora::date
      AND (pp.fecha_hasta IS NULL OR pp.fecha_hasta >= v.fecha_hora::date)
    ORDER BY pp.fecha_desde DESC
    LIMIT 1
) AS lista ON true
ORDER BY dv.id
