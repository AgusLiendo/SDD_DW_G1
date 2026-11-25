-- Base para las preguntas visuales. Cada fila conserva el grano de dw.th_ventas.
SELECT
    make_date(t.anio, t.id_mes_anio % 100, 1) AS mes,
    f.id_sucursal,
    s.nombre_sucursal AS sucursal,
    f.id_producto,
    p.nombre_producto AS producto,
    f.id_tipo_cliente,
    tc.nombre_tipo_cliente AS tipo_cliente,
    f.id_promocion,
    pr.nombre_promocion AS promocion,
    f.cantidad_unidades,
    f.monto_total,
    f.monto_total_descuento,
    f.dias_con_ventas
FROM dw.th_ventas AS f
JOIN dw.dim_tiempo AS t ON t.id_mes_anio = f.id_tiempo
JOIN dw.dim_sucursal AS s ON s.id_sucursal = f.id_sucursal
JOIN dw.dim_producto AS p ON p.id_producto = f.id_producto
JOIN dw.dim_tipo_cliente AS tc ON tc.id_tipo_cliente = f.id_tipo_cliente
JOIN dw.dim_promocion AS pr ON pr.id_promocion = f.id_promocion