-- =====================================================
-- SCRIPT DE INICIALIZACIÓN SQL SERVER - BODEGA PEIRANO (AMPLIADO)
-- Base de datos: BodegaPeiranoDBF
-- Tablas Transaccionales (Inventario, Ventas, Promociones)
-- =====================================================

IF NOT EXISTS (SELECT * FROM sys.databases WHERE name = 'BodegaPeiranoDBF')
BEGIN
    CREATE DATABASE BodegaPeiranoDBF;
END
GO

USE BodegaPeiranoDBF;
GO

-- =====================================================
-- 1. TABLA: INVENTARIO (TRANSACCIONAL)
-- =====================================================
IF OBJECT_ID('inventario', 'U') IS NULL
BEGIN
    CREATE TABLE inventario (
        id_inventario INT IDENTITY(1,1) NOT NULL,
        id_producto INT NOT NULL, -- Referencia lógica a MongoDB
        id_almacen INT NOT NULL,  -- Referencia lógica a MongoDB
        stock_actual DECIMAL(10,2) NOT NULL,
        stock_minimo DECIMAL(10,2) NOT NULL,
        ultima_actualizacion DATETIME NOT NULL DEFAULT GETDATE(),
        estado VARCHAR(10) NOT NULL DEFAULT 'activo',
        CONSTRAINT inventario_pk PRIMARY KEY (id_inventario),
        CONSTRAINT inventario_stock_check CHECK (stock_actual >= 0 AND stock_minimo >= 0)
    );
END
GO

-- =====================================================
-- 2. TABLA: VENTA (TRANSACCIÓN PRINCIPAL)
-- =====================================================
IF OBJECT_ID('venta', 'U') IS NULL
BEGIN
    CREATE TABLE venta (
        id_venta INT IDENTITY(1,1) NOT NULL,
        fecha_venta DATETIME2 NOT NULL DEFAULT GETDATE(),
        tipo_documento VARCHAR(20) NOT NULL,
        numero_documento VARCHAR(20) NOT NULL,
        estado CHAR(1) NOT NULL DEFAULT 'C', -- C=Completada, A=Anulada
        total DECIMAL(10,2) NOT NULL,
        referencia_transaccion VARCHAR(100) NULL,
        id_cliente INT NOT NULL, -- Referencia lógica a MongoDB
        id_almacen INT NOT NULL, -- Referencia lógica a MongoDB
        id_metodo_pago INT NOT NULL, -- Referencia lógica a MongoDB
        CONSTRAINT venta_pk PRIMARY KEY (id_venta),
        CONSTRAINT venta_total_positivo CHECK (total > 0),
        CONSTRAINT venta_estado_check CHECK (estado IN ('C','A')),
        CONSTRAINT venta_tipo_doc_check CHECK (tipo_documento IN ('Boleta', 'Factura', 'Ticket')),
        CONSTRAINT venta_documento_unico UNIQUE (tipo_documento, numero_documento)
    );
END
GO

-- =====================================================
-- 3. TABLA: DETALLE_VENTA
-- =====================================================
IF OBJECT_ID('detalle_venta', 'U') IS NULL
BEGIN
    CREATE TABLE detalle_venta (
        id_detalle_venta INT IDENTITY(1,1) NOT NULL,
        id_venta INT NOT NULL,
        id_producto INT NOT NULL, -- Referencia lógica a MongoDB
        cantidad DECIMAL(10,2) NOT NULL,
        precio_unitario DECIMAL(10,2) NOT NULL,
        descuento DECIMAL(10,2) NULL DEFAULT 0,
        subtotal DECIMAL(10,2) NOT NULL,
        CONSTRAINT detalle_venta_pk PRIMARY KEY (id_detalle_venta),
        CONSTRAINT detalle_cantidad_positiva CHECK (cantidad > 0),
        CONSTRAINT detalle_subtotal_check CHECK (subtotal = (cantidad * precio_unitario) - descuento)
    );
END
GO

-- =====================================================
-- 4. TABLA: PROMOCION (CABECERA)
-- =====================================================
IF OBJECT_ID('promocion', 'U') IS NULL
BEGIN
    CREATE TABLE promocion (
        id_promocion INT IDENTITY(1,1) NOT NULL,
        nombre VARCHAR(100) NOT NULL,
        descripcion VARCHAR(255) NULL,
        fecha_inicio DATETIME NOT NULL,
        fecha_fin DATETIME NOT NULL,
        tipo_promocion CHAR(1) NOT NULL, -- 'P' = Porcentaje por Producto, 'K' = Pack/Combo
        descuento_porcentaje DECIMAL(5,2) NULL, -- Ej: 10.00 (para un 10%)
        monto_fijo_pack DECIMAL(10,2) NULL,    -- Si el pack tiene un precio final cerrado
        estado BIT NOT NULL DEFAULT 1,
        CONSTRAINT promocion_pk PRIMARY KEY (id_promocion),
        CONSTRAINT promocion_fechas_check CHECK (fecha_fin > fecha_inicio),
        CONSTRAINT promocion_tipo_check CHECK (tipo_promocion IN ('P', 'K')),
        CONSTRAINT promocion_valores_check CHECK (
            (tipo_promocion = 'P' AND descuento_porcentaje IS NOT NULL AND monto_fijo_pack IS NULL) OR
            (tipo_promocion = 'K' AND monto_fijo_pack IS NOT NULL)
        )
    );
END
GO

-- =====================================================
-- 5. TABLA: PROMOCION_PRODUCTO (RELACIÓN CON CANTIDAD)
-- =====================================================
IF OBJECT_ID('promocion_producto', 'U') IS NULL
BEGIN
    CREATE TABLE promocion_producto (
        id_promocion_producto INT IDENTITY(1,1) NOT NULL,
        id_promocion INT NOT NULL,
        id_producto INT NOT NULL, -- Referencia lógica a MongoDB
        cantidad_requerida INT NOT NULL DEFAULT 1,
        aplica_descuento_adicional BIT NOT NULL DEFAULT 0,
        CONSTRAINT promocion_producto_pk PRIMARY KEY (id_promocion_producto),
        CONSTRAINT promocion_producto_unico UNIQUE (id_promocion, id_producto),
        CONSTRAINT promocion_producto_cantidad_check CHECK (cantidad_requerida > 0)
    );
END
GO

-- =====================================================
-- 6. TABLA: NOTIFICACION_PROMOCION (ALERTAS IA / CAMPAÑAS)
-- =====================================================
IF OBJECT_ID('notificacion_promocion', 'U') IS NULL
BEGIN
    CREATE TABLE notificacion_promocion (
        id_notificacion INT IDENTITY(1,1) NOT NULL,
        id_promocion INT NOT NULL,
        mensaje VARCHAR(500) NOT NULL,
        canal VARCHAR(20) NOT NULL, -- 'EMAIL', 'WHATSAPP', 'APP'
        estado VARCHAR(20) NOT NULL DEFAULT 'PENDIENTE', -- 'PENDIENTE', 'ENVIADO', 'FALLIDO'
        fecha_programada DATETIME NOT NULL,
        fecha_envio DATETIME NULL,
        CONSTRAINT notificacion_promocion_pk PRIMARY KEY (id_notificacion),
        CONSTRAINT notificacion_canal_check CHECK (canal IN ('EMAIL', 'WHATSAPP', 'APP')),
        CONSTRAINT notificacion_estado_check CHECK (estado IN ('PENDIENTE', 'ENVIADO', 'FALLIDO'))
    );
END
GO

-- =====================================================
-- 7. CLAVES FORÁNEAS TRANSACCIONALES
-- =====================================================
IF NOT EXISTS (SELECT * FROM sys.foreign_keys WHERE name = 'detalle_venta_venta_fk')
BEGIN
    ALTER TABLE detalle_venta ADD CONSTRAINT detalle_venta_venta_fk
        FOREIGN KEY (id_venta) REFERENCES venta (id_venta) ON DELETE CASCADE;
END
GO

IF NOT EXISTS (SELECT * FROM sys.foreign_keys WHERE name = 'promocion_producto_promocion_fk')
BEGIN
    ALTER TABLE promocion_producto ADD CONSTRAINT promocion_producto_promocion_fk
        FOREIGN KEY (id_promocion) REFERENCES promocion (id_promocion) ON DELETE CASCADE;
END
GO

IF NOT EXISTS (SELECT * FROM sys.foreign_keys WHERE name = 'notificacion_promocion_promocion_fk')
BEGIN
    ALTER TABLE notificacion_promocion ADD CONSTRAINT notificacion_promocion_promocion_fk
        FOREIGN KEY (id_promocion) REFERENCES promocion (id_promocion) ON DELETE CASCADE;
END
GO

-- =====================================================
-- 8. INSERCIÓN DE DATOS TRANSACCIONALES (AMPLIADOS)
-- =====================================================

-- 1. INVENTARIO (Asignando productos a diferentes almacenes 1, 2, 3 y 4)
IF NOT EXISTS (SELECT * FROM inventario)
BEGIN
    INSERT INTO inventario (id_producto, id_almacen, stock_actual, stock_minimo) VALUES
    (1, 1, 50.00, 10.00), (2, 1, 40.00, 10.00), (7, 1, 100.00, 20.00), (10, 1, 30.00, 5.00), (12, 1, 60.00, 15.00),
    (1, 2, 20.00, 5.00), (3, 2, 35.00, 10.00), (4, 2, 15.00, 3.00), (5, 2, 8.00, 10.00), -- Alerta de stock bajo
    (7, 3, 45.00, 10.00), (8, 3, 60.00, 15.00), (9, 3, 12.00, 20.00), -- Alerta de stock bajo
    (10, 4, 80.00, 15.00), (11, 4, 50.00, 10.00), (13, 4, 25.00, 5.00);
END
GO

-- 2. VENTAS Y DETALLE_VENTA (Distribuidas en varios días y almacenes)
IF NOT EXISTS (SELECT * FROM venta)
BEGIN
    INSERT INTO venta (fecha_venta, tipo_documento, numero_documento, estado, total, referencia_transaccion, id_cliente, id_almacen, id_metodo_pago) VALUES
    ('2026-11-01 10:00:00', 'Boleta', 'B001-0001', 'C', 60.00, 'YAPE-123', 1, 1, 2),
    ('2026-11-02 11:30:00', 'Factura', 'F001-0001', 'C', 120.00, 'TRF-456', 5, 4, 5),
    ('2026-11-03 15:45:00', 'Boleta', 'B001-0002', 'C', 90.00, 'EFECTIVO', 2, 2, 1),
    ('2026-11-04 09:15:00', 'Ticket', 'T001-0001', 'C', 22.00, 'PLIN-789', 3, 3, 3),
    ('2026-11-05 16:20:00', 'Boleta', 'B001-0003', 'C', 45.00, 'YAPE-321', 4, 1, 2),
    ('2026-11-06 12:00:00', 'Factura', 'F001-0002', 'A', 150.00, 'TRF-999', 5, 4, 5), -- Venta Anulada
    ('2026-11-07 14:30:00', 'Boleta', 'B001-0004', 'C', 120.00, 'TARJETA', 1, 2, 4),
    ('2026-11-08 10:10:00', 'Ticket', 'T001-0002', 'C', 24.00, 'EFECTIVO', 2, 4, 1);

    IF NOT EXISTS (SELECT * FROM detalle_venta)
    BEGIN
        INSERT INTO detalle_venta (id_venta, id_producto, cantidad, precio_unitario, descuento, subtotal) VALUES
        (1, 1, 2.00, 30.00, 0.00, 60.00),
        (2, 6, 1.00, 120.00, 0.00, 120.00),
        (3, 1, 3.00, 30.00, 0.00, 90.00),
        (4, 7, 1.00, 22.00, 0.00, 22.00),
        (5, 3, 1.00, 30.00, 0.00, 30.00), (5, 12, 2.00, 7.50, 0.00, 15.00),
        (6, 4, 1.00, 150.00, 0.00, 150.00),
        (7, 4, 1.00, 120.00, 0.00, 120.00),
        (8, 10, 2.00, 12.00, 0.00, 24.00);
    END
END
GO

-- 3. PROMOCIONES Y DETALLE
IF NOT EXISTS (SELECT * FROM promocion)
BEGIN
    INSERT INTO promocion (nombre, descripcion, fecha_inicio, fecha_fin, tipo_promocion, descuento_porcentaje, monto_fijo_pack, estado)
    VALUES ('Semana del Pisco', '15% desc en Piscos seleccionados', '2026-07-01', '2026-07-31', 'P', 15.00, NULL, 1);

    INSERT INTO promocion (nombre, descripcion, fecha_inicio, fecha_fin, tipo_promocion, descuento_porcentaje, monto_fijo_pack, estado)
    VALUES ('Pack Fiestas Patrias', 'Pisco + 2 Sangrías + Jarabe', '2026-07-15', '2026-07-30', 'K', NULL, 50.00, 1);

    IF NOT EXISTS (SELECT * FROM promocion_producto)
    BEGIN
        INSERT INTO promocion_producto (id_promocion, id_producto, cantidad_requerida, aplica_descuento_adicional) VALUES
        (1, 1, 1, 0), (1, 2, 1, 0), (1, 3, 1, 0),
        (2, 1, 1, 0), (2, 10, 2, 0), (2, 12, 1, 0);
    END
END
GO

PRINT '✅ Base de datos BodegaPeiranoDBF e inicialización ampliada completada con éxito.';
GO
