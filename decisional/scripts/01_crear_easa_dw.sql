-- ============================================================================
-- EASA - PPAI SSD G1 | Implementación inicial del Data Warehouse en PostgreSQL
-- Basado en PPAI_Entrega3_SSD_G1.pdf (2026), con apoyo de Entrega 2 para
-- las consultas 3, 4 y 5, que no están desarrolladas en el nuevo documento.
--
-- REQUIERE: estar conectado a la base easa_dw (VACIA).
-- NO EJECUTAR EN easa_oltp. No se modifica el origen transaccional.
-- Versión: borrador físico v0.1 para revisión del equipo.
-- ============================================================================

BEGIN;

DO $guard$
BEGIN
    IF current_database() <> 'easa_dw' THEN
        RAISE EXCEPTION 'Base incorrecta: conectado a %, se requiere easa_dw', current_database();
    END IF;
END
$guard$;

CREATE SCHEMA dw;
COMMENT ON SCHEMA dw IS 'Modelo decisional de Easa. Fuente: OLTP easa_oltp, transformado por ETL.';

-- ==========================================================================
-- DIMENSIONES CONFORMADAS
-- En esta versión se conservan las claves naturales OLTP para facilitar
-- el mapeo con KNIME. Si se historizan atributos, introducir surrogate keys.
-- ==========================================================================

CREATE TABLE dw.dim_tiempo (
    id_tiempo          INTEGER PRIMARY KEY, -- YYYYMM, por ejemplo 202611
    anio               SMALLINT NOT NULL CHECK (anio BETWEEN 1900 AND 2200),
    mes                SMALLINT NOT NULL CHECK (mes BETWEEN 1 AND 12),
    nombre_mes         VARCHAR(20) NOT NULL,
    trimestre          SMALLINT NOT NULL CHECK (trimestre BETWEEN 1 AND 4),
    fecha_inicio_mes   DATE NOT NULL UNIQUE,
    CONSTRAINT uq_dim_tiempo_periodo UNIQUE (anio, mes),
    CONSTRAINT ck_dim_tiempo_id CHECK (id_tiempo = anio * 100 + mes),
    CONSTRAINT ck_dim_tiempo_inicio CHECK (
        EXTRACT(DAY FROM fecha_inicio_mes) = 1
        AND EXTRACT(YEAR FROM fecha_inicio_mes) = anio
        AND EXTRACT(MONTH FROM fecha_inicio_mes) = mes
    ),
    CONSTRAINT ck_dim_tiempo_trimestre CHECK (trimestre = ((mes - 1) / 3) + 1)
);

CREATE TABLE dw.dim_sucursal (
    id_sucursal        BIGINT PRIMARY KEY, -- sucursal.id del OLTP
    nombre_sucursal    VARCHAR(150) NOT NULL,
    ciudad             VARCHAR(120),
    tiene_planta       BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE dw.dim_producto (
    id_producto        BIGINT PRIMARY KEY, -- producto.id del OLTP
    nombre_producto    VARCHAR(150) NOT NULL,
    tipo_producto      VARCHAR(120),
    unidad             VARCHAR(80)
);

CREATE TABLE dw.dim_tipo_cliente (
    id_tipo_cliente    BIGINT PRIMARY KEY, -- tipo_cliente.id del OLTP
    nombre_tipo_cliente VARCHAR(120) NOT NULL
);

CREATE TABLE dw.dim_promocion (
    id_promocion       BIGINT PRIMARY KEY, -- promocion.id del OLTP; 0 = sin promoción
    nombre_promocion   VARCHAR(150) NOT NULL,
    tipo_promocion     VARCHAR(120),
    valor              NUMERIC(14,2),
    fecha_desde        DATE,
    fecha_hasta        DATE,
    CONSTRAINT ck_dim_promocion_vigencia CHECK (
        fecha_hasta IS NULL OR fecha_desde IS NULL OR fecha_hasta >= fecha_desde
    )
);

CREATE TABLE dw.dim_proveedor (
    id_proveedor       BIGINT PRIMARY KEY, -- proveedor.id del OLTP
    nombre_proveedor   VARCHAR(200) NOT NULL
);

CREATE TABLE dw.dim_estado_compra (
    id_estado_compra   BIGINT PRIMARY KEY, -- estado.id con ambito='compra'
    nombre_estado      VARCHAR(120) NOT NULL
);

CREATE TABLE dw.dim_insumo (
    id_insumo          BIGINT PRIMARY KEY, -- insumo.id del OLTP
    nombre_insumo      VARCHAR(150) NOT NULL,
    unidad             VARCHAR(80)
);

-- Miembro especial: evita NULL en la clave compuesta de TH Ventas.
INSERT INTO dw.dim_promocion (id_promocion, nombre_promocion)
VALUES (0, 'Sin promoción');

-- Dimensión tiempo: meses históricos de prueba y margen de crecimiento.
-- Los meses futuros en la dimensión NO implican hechos futuros cargados.
INSERT INTO dw.dim_tiempo (id_tiempo, anio, mes, nombre_mes, trimestre, fecha_inicio_mes)
SELECT
    EXTRACT(YEAR FROM f)::INTEGER * 100 + EXTRACT(MONTH FROM f)::INTEGER,
    EXTRACT(YEAR FROM f)::SMALLINT,
    EXTRACT(MONTH FROM f)::SMALLINT,
    CASE EXTRACT(MONTH FROM f)::INTEGER
      WHEN 1 THEN 'Enero' WHEN 2 THEN 'Febrero' WHEN 3 THEN 'Marzo'
      WHEN 4 THEN 'Abril' WHEN 5 THEN 'Mayo' WHEN 6 THEN 'Junio'
      WHEN 7 THEN 'Julio' WHEN 8 THEN 'Agosto' WHEN 9 THEN 'Septiembre'
      WHEN 10 THEN 'Octubre' WHEN 11 THEN 'Noviembre' ELSE 'Diciembre'
    END,
    EXTRACT(QUARTER FROM f)::SMALLINT,
    f::DATE
FROM GENERATE_SERIES(DATE '2023-01-01', DATE '2030-12-01', INTERVAL '1 month') AS g(f);

-- ==========================================================================
-- ÁREA VENTAS: CONSULTAS 1 Y 2 + MEDIDAS PROPUESTAS EN ENTREGA 3
-- GRANO: UNA FILA POR MES + SUCURSAL + PRODUCTO + TIPO CLIENTE + PROMOCIÓN.
--  - Importes y unidades son aditivos.
--  - dias_con_ventas NO es aditivo al cambiar dimensiones ni meses.
--  - Los porcentajes se calculan en vistas/ROLAP, NO aquí.
--  - monto_total_descuento depende de validar precio de lista histórico.
-- ==========================================================================

CREATE TABLE dw.th_ventas (
    id_tiempo                INTEGER NOT NULL REFERENCES dw.dim_tiempo(id_tiempo),
    id_sucursal              BIGINT NOT NULL REFERENCES dw.dim_sucursal(id_sucursal),
    id_producto              BIGINT NOT NULL REFERENCES dw.dim_producto(id_producto),
    id_tipo_cliente          BIGINT NOT NULL REFERENCES dw.dim_tipo_cliente(id_tipo_cliente),
    id_promocion             BIGINT NOT NULL REFERENCES dw.dim_promocion(id_promocion),
    cantidad_unidades        NUMERIC(20,3) NOT NULL DEFAULT 0 CHECK (cantidad_unidades >= 0),
    monto_total              NUMERIC(20,2) NOT NULL DEFAULT 0 CHECK (monto_total >= 0),
    unidades_con_promocion   NUMERIC(20,3) NOT NULL DEFAULT 0 CHECK (unidades_con_promocion >= 0),
    monto_con_promocion      NUMERIC(20,2) NOT NULL DEFAULT 0 CHECK (monto_con_promocion >= 0),
    monto_total_descuento    NUMERIC(20,2), -- NULL si no se pudo reconstruir con calidad
    dias_con_ventas          SMALLINT NOT NULL DEFAULT 0 CHECK (dias_con_ventas BETWEEN 0 AND 31),
    cantidad_detalles        INTEGER NOT NULL DEFAULT 0 CHECK (cantidad_detalles >= 0),
    CONSTRAINT pk_th_ventas PRIMARY KEY (
        id_tiempo, id_sucursal, id_producto, id_tipo_cliente, id_promocion
    ),
    CONSTRAINT ck_th_ventas_promocion CHECK (
        unidades_con_promocion <= cantidad_unidades AND
        monto_con_promocion <= monto_total AND
        (id_promocion <> 0 OR (unidades_con_promocion = 0 AND monto_con_promocion = 0))
    ),
    CONSTRAINT ck_th_ventas_descuento CHECK (
        monto_total_descuento IS NULL OR monto_total_descuento >= 0
    )
);

COMMENT ON COLUMN dw.th_ventas.dias_con_ventas IS
 'COUNT DISTINCT(fecha) dentro de la combinación de las 5 dimensiones. NO SUMAR al consolidar grupos; usar dw.aux_dias_venta.';
COMMENT ON COLUMN dw.th_ventas.monto_total_descuento IS
 'Cargar sólo tras validar precio de lista vigente versus precio final en detalle_venta; NULL significa no determinable.';

-- Hecho sin medidas (factless) diario para recuperar el DISTINCT correcto
-- de días incluso al quitar Promoción u otras dimensiones de la consulta.
CREATE TABLE dw.aux_dias_venta (
    fecha_venta       DATE NOT NULL,
    id_tiempo         INTEGER NOT NULL REFERENCES dw.dim_tiempo(id_tiempo),
    id_sucursal       BIGINT NOT NULL REFERENCES dw.dim_sucursal(id_sucursal),
    id_producto       BIGINT NOT NULL REFERENCES dw.dim_producto(id_producto),
    id_tipo_cliente   BIGINT NOT NULL REFERENCES dw.dim_tipo_cliente(id_tipo_cliente),
    id_promocion      BIGINT NOT NULL REFERENCES dw.dim_promocion(id_promocion),
    CONSTRAINT pk_aux_dias_venta PRIMARY KEY (
        fecha_venta, id_sucursal, id_producto, id_tipo_cliente, id_promocion
    ),
    CONSTRAINT ck_aux_dias_venta_periodo CHECK (
        id_tiempo = EXTRACT(YEAR FROM fecha_venta)::INTEGER * 100 +
                    EXTRACT(MONTH FROM fecha_venta)::INTEGER
    )
);

-- ==========================================================================
-- ÁREA PRODUCCIÓN: CONSULTA 3
-- La entrega 2 dibuja una sola TH con origen y destino, pero sumar la
-- producción al cruzarla con varios repartos DUPLICARÍA unidades.
-- Se divide en producción (origen) y distribución (origen/destino).
-- ===========================================================================

CREATE TABLE dw.th_produccion (
    id_tiempo                INTEGER NOT NULL REFERENCES dw.dim_tiempo(id_tiempo),
    id_producto              BIGINT NOT NULL REFERENCES dw.dim_producto(id_producto),
    id_sucursal_productora   BIGINT NOT NULL REFERENCES dw.dim_sucursal(id_sucursal),
    cantidad_unidades_producidas NUMERIC(20,3) NOT NULL DEFAULT 0
        CHECK (cantidad_unidades_producidas >= 0),
    cantidad_instancias      INTEGER NOT NULL DEFAULT 0 CHECK (cantidad_instancias >= 0),
    CONSTRAINT pk_th_produccion PRIMARY KEY (
        id_tiempo, id_producto, id_sucursal_productora
    )
);

CREATE TABLE dw.th_distribucion (
    id_tiempo                INTEGER NOT NULL REFERENCES dw.dim_tiempo(id_tiempo),
    id_producto              BIGINT NOT NULL REFERENCES dw.dim_producto(id_producto),
    id_sucursal_productora   BIGINT NOT NULL REFERENCES dw.dim_sucursal(id_sucursal),
    id_sucursal_destino      BIGINT NOT NULL REFERENCES dw.dim_sucursal(id_sucursal),
    cantidad_unidades_distribuidas NUMERIC(20,3) NOT NULL DEFAULT 0
        CHECK (cantidad_unidades_distribuidas >= 0),
    CONSTRAINT pk_th_distribucion PRIMARY KEY (
        id_tiempo, id_producto, id_sucursal_productora, id_sucursal_destino
    )
);

-- ==========================================================================
-- ÁREA COMPRAS: CONSULTA 4
-- Los importes se atribuyen al MES DE LA COMPRA; pagos/saldo/estado se
-- presentan como fotografía al día fecha_corte, no como historia mensual.
-- ==========================================================================

CREATE TABLE dw.th_compras (
    id_tiempo              INTEGER NOT NULL REFERENCES dw.dim_tiempo(id_tiempo),
    id_proveedor           BIGINT NOT NULL REFERENCES dw.dim_proveedor(id_proveedor),
    id_estado_compra       BIGINT NOT NULL REFERENCES dw.dim_estado_compra(id_estado_compra),
    monto_comprado         NUMERIC(20,2) NOT NULL DEFAULT 0 CHECK (monto_comprado >= 0),
    monto_pagado           NUMERIC(20,2) NOT NULL DEFAULT 0 CHECK (monto_pagado >= 0),
    saldo_pendiente        NUMERIC(20,2) NOT NULL DEFAULT 0 CHECK (saldo_pendiente >= 0),
    cantidad_compras       INTEGER NOT NULL DEFAULT 0 CHECK (cantidad_compras >= 0),
    fecha_corte            DATE NOT NULL,
    CONSTRAINT pk_th_compras PRIMARY KEY (
        id_tiempo, id_proveedor, id_estado_compra
    ),
    CONSTRAINT ck_th_compras_saldos CHECK (
        ABS(monto_comprado - monto_pagado - saldo_pendiente) <= 0.02
    )
);

COMMENT ON TABLE dw.th_compras IS
 'Fotografía de pagos/estado a fecha_corte agrupada por fecha de COMPRA. Recargar para actualizar saldo actual; NO es serie histórica de saldos.';

-- ==========================================================================
-- ÁREA AJUSTE DE STOCK: CONSULTA 5
-- La definición textual original analiza INSUMOS. Los ajustes a productos
-- podrán modelarse por separado si el equipo decide ampliar la consulta.
-- ==========================================================================

CREATE TABLE dw.th_ajustes_stock (
    id_tiempo                  INTEGER NOT NULL REFERENCES dw.dim_tiempo(id_tiempo),
    id_sucursal                BIGINT NOT NULL REFERENCES dw.dim_sucursal(id_sucursal),
    id_insumo                  BIGINT NOT NULL REFERENCES dw.dim_insumo(id_insumo),
    cantidad_ajustes           INTEGER NOT NULL DEFAULT 0 CHECK (cantidad_ajustes >= 0),
    unidades_ajustadas_netas   NUMERIC(20,3) NOT NULL DEFAULT 0,
    unidades_ajustadas_abs     NUMERIC(20,3) NOT NULL DEFAULT 0 CHECK (unidades_ajustadas_abs >= 0),
    CONSTRAINT pk_th_ajustes_stock PRIMARY KEY (id_tiempo, id_sucursal, id_insumo),
    CONSTRAINT ck_th_ajustes_magnitud CHECK (
        ABS(unidades_ajustadas_netas) <= unidades_ajustadas_abs
    )
);

-- ==========================================================================
-- INDICES auxiliares para filtros OLAP
-- ==========================================================================
CREATE INDEX idx_th_ventas_producto ON dw.th_ventas (id_producto, id_tiempo);
CREATE INDEX idx_th_ventas_sucursal_cliente ON dw.th_ventas (id_sucursal, id_tipo_cliente, id_tiempo);
CREATE INDEX idx_th_ventas_promocion ON dw.th_ventas (id_promocion, id_tiempo);
CREATE INDEX idx_aux_dias_producto_fecha ON dw.aux_dias_venta (id_producto, fecha_venta);
CREATE INDEX idx_th_produccion_productora ON dw.th_produccion (id_sucursal_productora, id_tiempo);
CREATE INDEX idx_th_distribucion_destino ON dw.th_distribucion (id_sucursal_destino, id_tiempo);
CREATE INDEX idx_th_compras_proveedor ON dw.th_compras (id_proveedor, id_tiempo);
CREATE INDEX idx_th_ajustes_insumo ON dw.th_ajustes_stock (id_insumo, id_tiempo);

-- ==========================================================================
-- VISTAS: SUMARIZADAS Y MEDIDAS ROLAP (no duplicar porcentajes almacenados)
-- ==========================================================================

-- Sumarizada 1. Por trimestre, sucursal y segmento. Filtrar 6 meses en BI.
CREATE VIEW dw.vw_ventas_sucursal_segmento_trimestre AS
SELECT t.anio, t.trimestre, v.id_sucursal, v.id_tipo_cliente,
       SUM(v.monto_total)::NUMERIC(22,2) AS monto_total,
       SUM(v.cantidad_unidades)::NUMERIC(22,3) AS cantidad_unidades
FROM dw.th_ventas AS v
JOIN dw.dim_tiempo AS t ON t.id_tiempo = v.id_tiempo
GROUP BY t.anio, t.trimestre, v.id_sucursal, v.id_tipo_cliente;

-- Sumarizada 2. Guardar numerador y denominador: porcentaje NO aditivo.
CREATE VIEW dw.vw_dependencia_promociones AS
SELECT v.id_tiempo, v.id_producto, v.id_tipo_cliente,
       SUM(v.unidades_con_promocion)::NUMERIC(22,3) AS unidades_promocionadas,
       SUM(v.cantidad_unidades)::NUMERIC(22,3) AS unidades_totales,
       (100 * SUM(v.unidades_con_promocion) /
           NULLIF(SUM(v.cantidad_unidades), 0))::NUMERIC(12,4)
           AS porcentaje_unidades_promocionadas
FROM dw.th_ventas AS v
GROUP BY v.id_tiempo, v.id_producto, v.id_tipo_cliente;

-- Nueva métrica ROLAP. Por trimestre, sucursal y tipo cliente.
CREATE VIEW dw.vw_participacion_monetaria_promociones AS
SELECT t.anio, t.trimestre, v.id_sucursal, v.id_tipo_cliente,
       SUM(v.monto_con_promocion)::NUMERIC(22,2) AS importe_promocionado,
       SUM(v.monto_total)::NUMERIC(22,2) AS importe_total,
       (100 * SUM(v.monto_con_promocion) /
           NULLIF(SUM(v.monto_total), 0))::NUMERIC(12,4)
           AS porcentaje_importe_promocionado
FROM dw.th_ventas v
JOIN dw.dim_tiempo t ON t.id_tiempo = v.id_tiempo
GROUP BY t.anio, t.trimestre, v.id_sucursal, v.id_tipo_cliente;

-- Días distintos. Para otros niveles de agregación, cambiar GROUP BY
-- sobre la tabla de presencia diaria: nunca sumar dias_con_ventas.
CREATE VIEW dw.vw_dias_con_ventas AS
SELECT id_tiempo, id_sucursal, id_producto, id_tipo_cliente, id_promocion,
       COUNT(DISTINCT fecha_venta)::INTEGER AS dias_con_ventas
FROM dw.aux_dias_venta
GROUP BY id_tiempo, id_sucursal, id_producto, id_tipo_cliente, id_promocion;

COMMIT;
