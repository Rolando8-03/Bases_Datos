SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
GO

/*=============================================================================
  PROYECTO TECHNOVA
  Administración de bases de datos, seguridad e interoperabilidad

  Autor: Rolando Enrique Mayorga Mena
  Motor: Microsoft SQL Server

  IMPORTANTE:
  - Las secciones de TechNova_Central deben ejecutarse en la instancia Central.
  - Las secciones de TechNova_Bodega deben ejecutarse en la instancia Bodega.
  - Los bloques de evidencia pueden ejecutarse por separado para tomar capturas.
  - Las contraseñas se incluyen porque forman parte de la configuración académica.
=============================================================================*/


/*=============================================================================
  PARTE I. SEDE CENTRAL
  Ejecutar esta sección en la instancia: ROLANDO8_03\UAMSQL
=============================================================================*/

/*-----------------------------------------------------------------------------
  1. Creación de la base de datos TechNova_Central
-----------------------------------------------------------------------------*/
USE master;
GO

IF DB_ID(N'TechNova_Central') IS NULL
BEGIN
    CREATE DATABASE TechNova_Central;
END;
GO

USE TechNova_Central;
GO

-- Los esquemas permiten separar las operaciones comerciales y de ventas.
IF SCHEMA_ID(N'comercial') IS NULL
    EXEC(N'CREATE SCHEMA comercial AUTHORIZATION dbo;');
GO

IF SCHEMA_ID(N'ventas') IS NULL
    EXEC(N'CREATE SCHEMA ventas AUTHORIZATION dbo;');
GO


/*-----------------------------------------------------------------------------
  2. Creación de las tablas de la Sede Central
-----------------------------------------------------------------------------*/
IF OBJECT_ID(N'comercial.Clientes', N'U') IS NULL
BEGIN
    CREATE TABLE comercial.Clientes
    (
        ClienteID     INT IDENTITY(1,1) PRIMARY KEY,
        RazonSocial   NVARCHAR(120) NOT NULL,
        Contacto      NVARCHAR(100),
        Ciudad        NVARCHAR(80) NOT NULL,
        Telefono      NVARCHAR(30),
        Correo        NVARCHAR(120),
        LimiteCredito DECIMAL(12,2) NOT NULL,
        Activo        BIT NOT NULL DEFAULT 1
    );
END;
GO

IF OBJECT_ID(N'ventas.Pedidos', N'U') IS NULL
BEGIN
    CREATE TABLE ventas.Pedidos
    (
        PedidoID   INT IDENTITY(1001,1) PRIMARY KEY,
        ClienteID  INT NOT NULL,
        FechaPedido DATE NOT NULL,
        Estado      NVARCHAR(20) NOT NULL,
        Total       DECIMAL(12,2) NOT NULL DEFAULT 0,

        CONSTRAINT FK_Pedidos_Clientes
            FOREIGN KEY (ClienteID)
            REFERENCES comercial.Clientes(ClienteID),

        CONSTRAINT CK_Pedidos_Estado
            CHECK (Estado IN
                (N'Pendiente', N'Procesando', N'Facturado',
                 N'Entregado', N'Cancelado'))
    );
END;
GO

IF OBJECT_ID(N'ventas.DetallePedido', N'U') IS NULL
BEGIN
    CREATE TABLE ventas.DetallePedido
    (
        DetalleID     INT IDENTITY(1,1) PRIMARY KEY,
        PedidoID      INT NOT NULL,
        ProductoID    INT NOT NULL,
        Cantidad      INT NOT NULL,
        PrecioUnitario DECIMAL(12,2) NOT NULL,

        CONSTRAINT FK_Detalle_Pedido
            FOREIGN KEY (PedidoID)
            REFERENCES ventas.Pedidos(PedidoID),

        CONSTRAINT CK_Detalle_Cantidad
            CHECK (Cantidad > 0),

        CONSTRAINT CK_Detalle_Precio
            CHECK (PrecioUnitario > 0)
    );
END;
GO


/*-----------------------------------------------------------------------------
  3. Carga de datos de prueba en TechNova_Central
  El IF evita insertar nuevamente los mismos datos al repetir el script.
-----------------------------------------------------------------------------*/
IF NOT EXISTS (SELECT 1 FROM comercial.Clientes)
BEGIN
    INSERT INTO comercial.Clientes
        (RazonSocial, Contacto, Ciudad, Telefono, Correo, LimiteCredito)
    VALUES
        (N'Soluciones Empresariales, S.A.', N'Ana López',
         N'Managua', N'2255-1001', N'ana.lopez@technova.test', 15000),
        (N'Comercial Delta', N'Carlos Ruiz',
         N'León', N'2311-2002', N'carlos.ruiz@technova.test', 10000),
        (N'Grupo Innovación', N'María Torres',
         N'Masaya', N'2522-3003', N'maria.torres@technova.test', 20000),
        (N'Servicios Digitales Nicaragua', N'José Hernández',
         N'Granada', N'2552-4004', N'jose.hernandez@technova.test', 12000),
        (N'Corporación Alfa', N'Laura Martínez',
         N'Managua', N'2255-5005', N'laura.martinez@technova.test', 25000);
END;
GO

IF NOT EXISTS (SELECT 1 FROM ventas.Pedidos)
BEGIN
    INSERT INTO ventas.Pedidos
        (ClienteID, FechaPedido, Estado, Total)
    VALUES
        (1, '2026-09-10', N'Facturado', 0),
        (2, '2026-09-11', N'Procesando', 0),
        (3, '2026-09-12', N'Pendiente', 0),
        (1, '2026-09-13', N'Entregado', 0),
        (4, '2026-09-14', N'Procesando', 0),
        (5, '2026-09-15', N'Pendiente', 0);
END;
GO

IF NOT EXISTS (SELECT 1 FROM ventas.DetallePedido)
BEGIN
    INSERT INTO ventas.DetallePedido
        (PedidoID, ProductoID, Cantidad, PrecioUnitario)
    VALUES
        (1001, 1, 2, 850.00),
        (1001, 4, 3, 25.00),
        (1002, 2, 1, 1200.00),
        (1002, 5, 2, 45.00),
        (1003, 3, 2, 650.00),
        (1003, 6, 5, 18.00),
        (1004, 1, 1, 850.00),
        (1004, 7, 2, 35.00),
        (1005, 8, 2, 240.00),
        (1005, 4, 4, 25.00),
        (1006, 2, 2, 1200.00),
        (1006, 6, 3, 18.00);
END;
GO

-- Se calcula el total de cada pedido con base en sus líneas de detalle.
UPDATE P
SET P.Total = X.TotalPedido
FROM ventas.Pedidos AS P
INNER JOIN
(
    SELECT
        PedidoID,
        SUM(Cantidad * PrecioUnitario) AS TotalPedido
    FROM ventas.DetallePedido
    GROUP BY PedidoID
) AS X
    ON P.PedidoID = X.PedidoID;
GO


/*-----------------------------------------------------------------------------
  4. Consultas de verificación de los datos de la Sede Central
-----------------------------------------------------------------------------*/
SELECT
    (SELECT COUNT(*) FROM comercial.Clientes) AS CantidadClientes,
    (SELECT COUNT(*) FROM ventas.Pedidos) AS CantidadPedidos,
    (SELECT COUNT(*) FROM ventas.DetallePedido) AS CantidadDetalles;
GO

SELECT
    ClienteID,
    RazonSocial,
    Contacto,
    Ciudad,
    Telefono,
    Correo,
    LimiteCredito,
    Activo
FROM comercial.Clientes
ORDER BY ClienteID;
GO

SELECT
    PedidoID,
    ClienteID,
    FechaPedido,
    Estado,
    Total
FROM ventas.Pedidos
ORDER BY PedidoID;
GO

SELECT
    DetalleID,
    PedidoID,
    ProductoID,
    Cantidad,
    PrecioUnitario,
    CAST(Cantidad * PrecioUnitario AS DECIMAL(12,2)) AS Subtotal
FROM ventas.DetallePedido
ORDER BY PedidoID, DetalleID;
GO


/*=============================================================================
  PARTE II. SEDE BODEGA
  Ejecutar esta sección en la instancia: ROLANDO8_03\BD_I
=============================================================================*/

/*-----------------------------------------------------------------------------
  5. Creación de la base de datos TechNova_Bodega
-----------------------------------------------------------------------------*/
USE master;
GO

IF DB_ID(N'TechNova_Bodega') IS NULL
BEGIN
    CREATE DATABASE TechNova_Bodega;
END;
GO

USE TechNova_Bodega;
GO

IF SCHEMA_ID(N'inventario') IS NULL
    EXEC(N'CREATE SCHEMA inventario AUTHORIZATION dbo;');
GO


/*-----------------------------------------------------------------------------
  6. Creación de las tablas de inventario
-----------------------------------------------------------------------------*/
IF OBJECT_ID(N'inventario.Productos', N'U') IS NULL
BEGIN
    CREATE TABLE inventario.Productos
    (
        ProductoID    INT IDENTITY(1,1) PRIMARY KEY,
        NombreProducto NVARCHAR(120) NOT NULL,
        Categoria      NVARCHAR(80) NOT NULL,
        PrecioVenta    DECIMAL(12,2) NOT NULL,
        Stock          INT NOT NULL,
        StockMinimo    INT NOT NULL,
        Activo         BIT NOT NULL DEFAULT 1,

        CONSTRAINT CK_Productos_Precio
            CHECK (PrecioVenta > 0),

        CONSTRAINT CK_Productos_Stock
            CHECK (Stock >= 0)
    );
END;
GO

IF OBJECT_ID(N'inventario.MovimientosInventario', N'U') IS NULL
BEGIN
    CREATE TABLE inventario.MovimientosInventario
    (
        MovimientoID   INT IDENTITY(1,1) PRIMARY KEY,
        ProductoID     INT NOT NULL,
        FechaMovimiento DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        TipoMovimiento  NVARCHAR(20) NOT NULL,
        Cantidad        INT NOT NULL,
        Referencia      NVARCHAR(100),

        CONSTRAINT FK_Movimientos_Producto
            FOREIGN KEY (ProductoID)
            REFERENCES inventario.Productos(ProductoID),

        CONSTRAINT CK_Movimiento_Tipo
            CHECK (TipoMovimiento IN (N'Entrada', N'Salida')),

        CONSTRAINT CK_Movimiento_Cantidad
            CHECK (Cantidad > 0)
    );
END;
GO


/*-----------------------------------------------------------------------------
  7. Carga de datos de prueba en TechNova_Bodega
-----------------------------------------------------------------------------*/
IF NOT EXISTS (SELECT 1 FROM inventario.Productos)
BEGIN
    INSERT INTO inventario.Productos
        (NombreProducto, Categoria, PrecioVenta, Stock, StockMinimo)
    VALUES
        (N'Laptop Empresarial 15"', N'Computadoras', 850.00, 20, 5),
        (N'Laptop Profesional 14"', N'Computadoras', 1200.00, 12, 4),
        (N'Monitor LED 27"', N'Monitores', 650.00, 15, 5),
        (N'Mouse Inalámbrico', N'Accesorios', 25.00, 50, 10),
        (N'Teclado Mecánico', N'Accesorios', 45.00, 35, 10),
        (N'Cable HDMI 2m', N'Accesorios', 18.00, 60, 15),
        (N'Hub USB-C', N'Accesorios', 35.00, 25, 8),
        (N'Router Empresarial', N'Redes', 240.00, 18, 5);
END;
GO

IF NOT EXISTS (SELECT 1 FROM inventario.MovimientosInventario)
BEGIN
    INSERT INTO inventario.MovimientosInventario
        (ProductoID, FechaMovimiento, TipoMovimiento, Cantidad, Referencia)
    VALUES
        (1, '2026-09-01', N'Entrada', 20, N'COMPRA-001'),
        (2, '2026-09-01', N'Entrada', 12, N'COMPRA-001'),
        (3, '2026-09-02', N'Entrada', 15, N'COMPRA-002'),
        (4, '2026-09-02', N'Entrada', 50, N'COMPRA-002'),
        (5, '2026-09-03', N'Entrada', 35, N'COMPRA-003'),
        (6, '2026-09-03', N'Entrada', 60, N'COMPRA-003'),
        (7, '2026-09-04', N'Entrada', 25, N'COMPRA-004'),
        (8, '2026-09-04', N'Entrada', 18, N'COMPRA-004'),
        (1, '2026-09-10', N'Salida', 2, N'PEDIDO-1001'),
        (4, '2026-09-10', N'Salida', 3, N'PEDIDO-1001'),
        (2, '2026-09-11', N'Salida', 1, N'PEDIDO-1002'),
        (5, '2026-09-11', N'Salida', 2, N'PEDIDO-1002');
END;
GO


/*-----------------------------------------------------------------------------
  8. Consultas de verificación de los datos de Bodega
-----------------------------------------------------------------------------*/
SELECT
    ProductoID,
    NombreProducto,
    Categoria,
    PrecioVenta,
    Stock,
    StockMinimo,
    Activo
FROM inventario.Productos
ORDER BY ProductoID;
GO

SELECT
    M.MovimientoID,
    M.FechaMovimiento,
    P.NombreProducto,
    M.TipoMovimiento,
    M.Cantidad,
    M.Referencia
FROM inventario.MovimientosInventario AS M
INNER JOIN inventario.Productos AS P
    ON M.ProductoID = P.ProductoID
ORDER BY M.FechaMovimiento, M.MovimientoID;
GO

-- Esta consulta resume la cantidad de movimientos y las unidades registradas.
SELECT
    TipoMovimiento,
    COUNT(*) AS CantidadMovimientos,
    SUM(Cantidad) AS TotalUnidades
FROM inventario.MovimientosInventario
GROUP BY TipoMovimiento
ORDER BY TipoMovimiento;
GO


/*=============================================================================
  PARTE III. SEGURIDAD, USUARIOS, ROLES Y PERMISOS
=============================================================================*/

/*-----------------------------------------------------------------------------
  9. Operador de ventas
  Ejecutar en la instancia Central.
-----------------------------------------------------------------------------*/
