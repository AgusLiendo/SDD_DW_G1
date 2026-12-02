-- Crear dentro de la transacción de carga. La última etapa la elimina.
CREATE TABLE dw.etl_ventas_detalle (
    id_detalle BIGINT PRIMARY KEY,
    id_venta BIGINT NOT NULL,
    fecha_venta DATE NOT NULL,
    id_sucursal BIGINT NOT NULL,
    nombre_sucursal TEXT NOT NULL,
    id_producto BIGINT NOT NULL,
    nombre_producto TEXT NOT NULL,
    tipo_producto TEXT NOT NULL,
    id_tipo_cliente BIGINT NOT NULL,
    nombre_tipo_cliente TEXT NOT NULL,
    id_promocion BIGINT CHECK (id_promocion <> 0),
    nombre_promocion TEXT,
    cantidad TEXT NOT NULL,
    precio_unitario_final TEXT NOT NULL,
    precio_unitario_lista TEXT
)