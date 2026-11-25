BEGIN;

DO $guard$
BEGIN
    IF current_database() <> 'easa_dw' THEN
        RAISE EXCEPTION 'Base incorrecta: conectado a %, se requiere easa_dw', current_database();
    END IF;
END
$guard$;

CREATE SCHEMA dw;

CREATE TABLE dw.dim_tiempo (
    id_mes_anio INTEGER PRIMARY KEY CHECK (id_mes_anio % 100 BETWEEN 1 AND 12),
    anio INTEGER NOT NULL CHECK (anio = id_mes_anio / 100),
    nombre_mes VARCHAR(20) NOT NULL
);

CREATE TABLE dw.dim_sucursal (
    id_sucursal BIGINT PRIMARY KEY,
    nombre_sucursal VARCHAR(150) NOT NULL
);

CREATE TABLE dw.dim_producto (
    id_producto BIGINT PRIMARY KEY,
    nombre_producto VARCHAR(150) NOT NULL
);

CREATE TABLE dw.dim_tipo_cliente (
    id_tipo_cliente BIGINT PRIMARY KEY,
    nombre_tipo_cliente VARCHAR(120) NOT NULL
);

CREATE TABLE dw.dim_promocion (
    id_promocion BIGINT PRIMARY KEY,
    nombre_promocion VARCHAR(150) NOT NULL
);

CREATE TABLE dw.th_ventas (
    id_tiempo INTEGER NOT NULL REFERENCES dw.dim_tiempo(id_mes_anio),
    id_sucursal BIGINT NOT NULL REFERENCES dw.dim_sucursal(id_sucursal),
    id_producto BIGINT NOT NULL REFERENCES dw.dim_producto(id_producto),
    id_tipo_cliente BIGINT NOT NULL REFERENCES dw.dim_tipo_cliente(id_tipo_cliente),
    id_promocion BIGINT NOT NULL REFERENCES dw.dim_promocion(id_promocion),
    cantidad_unidades NUMERIC NOT NULL CHECK (cantidad_unidades > 0),
    monto_total NUMERIC NOT NULL CHECK (monto_total >= 0),
    monto_total_descuento NUMERIC NOT NULL CHECK (monto_total_descuento >= 0),
    dias_con_ventas SMALLINT NOT NULL CHECK (dias_con_ventas BETWEEN 1 AND 31),
    PRIMARY KEY (id_tiempo, id_sucursal, id_producto, id_tipo_cliente, id_promocion)
);

COMMIT;