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
USE master;
GO

IF SUSER_ID(N'login_operador_ventas') IS NULL
BEGIN
    CREATE LOGIN login_operador_ventas
    WITH PASSWORD = N'$(VentasClave)',
         DEFAULT_DATABASE = TechNova_Central,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
END;
GO

USE TechNova_Central;
GO

IF DATABASE_PRINCIPAL_ID(N'usuario_operador_ventas') IS NULL
BEGIN
    CREATE USER usuario_operador_ventas
    FOR LOGIN login_operador_ventas;
END;
GO

IF DATABASE_PRINCIPAL_ID(N'rol_ventas') IS NULL
BEGIN
    CREATE ROLE rol_ventas AUTHORIZATION dbo;
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.database_role_members AS RM
    INNER JOIN sys.database_principals AS R
        ON RM.role_principal_id = R.principal_id
    INNER JOIN sys.database_principals AS U
        ON RM.member_principal_id = U.principal_id
    WHERE R.name = N'rol_ventas'
      AND U.name = N'usuario_operador_ventas'
)
BEGIN
    ALTER ROLE rol_ventas ADD MEMBER usuario_operador_ventas;
END;
GO

-- El operador puede consultar clientes y trabajar con pedidos y detalles.
GRANT SELECT
ON OBJECT::comercial.Clientes
TO rol_ventas;
GO

GRANT SELECT, INSERT
ON OBJECT::ventas.Pedidos
TO rol_ventas;
GO

GRANT SELECT, INSERT
ON OBJECT::ventas.DetallePedido
TO rol_ventas;
GO

-- Se niegan expresamente los cambios estructurales.
DENY ALTER ON SCHEMA::comercial TO rol_ventas;
DENY ALTER ON SCHEMA::ventas TO rol_ventas;
DENY CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE FUNCTION
TO rol_ventas;
GO


/*-----------------------------------------------------------------------------
  10. Operador de inventario
  Ejecutar en la instancia Bodega.
-----------------------------------------------------------------------------*/
USE master;
GO

IF SUSER_ID(N'login_operador_inventario') IS NULL
BEGIN
    CREATE LOGIN login_operador_inventario
    WITH PASSWORD = N'$(InventarioClave)',
         DEFAULT_DATABASE = TechNova_Bodega,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
END;
GO

USE TechNova_Bodega;
GO

IF DATABASE_PRINCIPAL_ID(N'usuario_operador_inventario') IS NULL
BEGIN
    CREATE USER usuario_operador_inventario
    FOR LOGIN login_operador_inventario;
END;
GO

IF DATABASE_PRINCIPAL_ID(N'rol_inventario') IS NULL
BEGIN
    CREATE ROLE rol_inventario AUTHORIZATION dbo;
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.database_role_members AS RM
    INNER JOIN sys.database_principals AS R
        ON RM.role_principal_id = R.principal_id
    INNER JOIN sys.database_principals AS U
        ON RM.member_principal_id = U.principal_id
    WHERE R.name = N'rol_inventario'
      AND U.name = N'usuario_operador_inventario'
)
BEGIN
    ALTER ROLE rol_inventario ADD MEMBER usuario_operador_inventario;
END;
GO

GRANT SELECT
ON OBJECT::inventario.Productos
TO rol_inventario;
GO

GRANT SELECT, INSERT
ON OBJECT::inventario.MovimientosInventario
TO rol_inventario;
GO

DENY INSERT, UPDATE, DELETE
ON OBJECT::inventario.Productos
TO rol_inventario;
GO

DENY ALTER ON SCHEMA::inventario TO rol_inventario;
DENY CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE FUNCTION
TO rol_inventario;
GO


/*-----------------------------------------------------------------------------
  11. Cuenta de consulta remota
  Ejecutar en la instancia Bodega.
-----------------------------------------------------------------------------*/
USE master;
GO

IF SUSER_ID(N'login_consulta_remota') IS NULL
BEGIN
    CREATE LOGIN login_consulta_remota
    WITH PASSWORD = N'$(ConsultaClave)',
         DEFAULT_DATABASE = TechNova_Bodega,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
END;
GO

USE TechNova_Bodega;
GO

IF DATABASE_PRINCIPAL_ID(N'usuario_consulta_remota') IS NULL
BEGIN
    CREATE USER usuario_consulta_remota
    FOR LOGIN login_consulta_remota;
END;
GO

IF DATABASE_PRINCIPAL_ID(N'rol_consulta_remota') IS NULL
BEGIN
    CREATE ROLE rol_consulta_remota AUTHORIZATION dbo;
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.database_role_members AS RM
    INNER JOIN sys.database_principals AS R
        ON RM.role_principal_id = R.principal_id
    INNER JOIN sys.database_principals AS U
        ON RM.member_principal_id = U.principal_id
    WHERE R.name = N'rol_consulta_remota'
      AND U.name = N'usuario_consulta_remota'
)
BEGIN
    ALTER ROLE rol_consulta_remota ADD MEMBER usuario_consulta_remota;
END;
GO

-- La cuenta remota solamente puede consultar el catálogo de productos.
GRANT SELECT
ON OBJECT::inventario.Productos
TO rol_consulta_remota;
GO

DENY INSERT, UPDATE, DELETE, ALTER
ON OBJECT::inventario.Productos
TO rol_consulta_remota;
GO

DENY ALTER ON SCHEMA::inventario TO rol_consulta_remota;
DENY CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE FUNCTION
TO rol_consulta_remota;
GO


/*-----------------------------------------------------------------------------
  12. Evidencia de login, usuario y base de datos asociada
-----------------------------------------------------------------------------*/

-- Ejecutar en TechNova_Central.
USE TechNova_Central;
GO

SELECT
    @@SERVERNAME AS Instancia,
    DB_NAME() AS BaseDatos,
    SP.name AS LoginSQL,
    DP.name AS UsuarioBaseDatos,
    DP.type_desc AS TipoUsuario,
    RP.name AS RolAsignado
FROM sys.database_principals AS DP
LEFT JOIN sys.server_principals AS SP
    ON DP.sid = SP.sid
LEFT JOIN sys.database_role_members AS DRM
    ON DP.principal_id = DRM.member_principal_id
LEFT JOIN sys.database_principals AS RP
    ON DRM.role_principal_id = RP.principal_id
WHERE DP.name = N'usuario_operador_ventas';
GO

-- Ejecutar en TechNova_Bodega.
USE TechNova_Bodega;
GO

SELECT
    @@SERVERNAME AS Instancia,
    DB_NAME() AS BaseDatos,
    SP.name AS LoginSQL,
    DP.name AS UsuarioBaseDatos,
    DP.type_desc AS TipoUsuario,
    RP.name AS RolAsignado
FROM sys.database_principals AS DP
LEFT JOIN sys.server_principals AS SP
    ON DP.sid = SP.sid
LEFT JOIN sys.database_role_members AS DRM
    ON DP.principal_id = DRM.member_principal_id
LEFT JOIN sys.database_principals AS RP
    ON DRM.role_principal_id = RP.principal_id
WHERE DP.name IN
(
    N'usuario_operador_inventario',
    N'usuario_consulta_remota'
)
ORDER BY DP.name;
GO


/*-----------------------------------------------------------------------------
  13. Evidencia de miembros y permisos de los roles
-----------------------------------------------------------------------------*/

-- Miembro y permisos del rol de ventas. Ejecutar en Central.
USE TechNova_Central;
GO

SELECT
    R.name AS Rol,
    U.name AS Usuario,
    P.state_desc AS Estado,
    P.permission_name AS Permiso,
    CASE
        WHEN P.class_desc = N'OBJECT_OR_COLUMN'
            THEN OBJECT_SCHEMA_NAME(P.major_id)
                 + N'.' + OBJECT_NAME(P.major_id)
        WHEN P.class_desc = N'SCHEMA'
            THEN N'SCHEMA::' + SCHEMA_NAME(P.major_id)
        WHEN P.class_desc = N'DATABASE'
            THEN DB_NAME()
        ELSE P.class_desc
    END AS Objeto
FROM sys.database_role_members AS RM
INNER JOIN sys.database_principals AS R
    ON RM.role_principal_id = R.principal_id
INNER JOIN sys.database_principals AS U
    ON RM.member_principal_id = U.principal_id
INNER JOIN sys.database_permissions AS P
    ON P.grantee_principal_id = R.principal_id
WHERE R.name = N'rol_ventas'
ORDER BY Objeto, Permiso;
GO

-- Miembros y permisos de los roles de Bodega.
USE TechNova_Bodega;
GO

SELECT
    R.name AS Rol,
    U.name AS Usuario,
    P.state_desc AS Estado,
    P.permission_name AS Permiso,
    CASE
        WHEN P.class_desc = N'OBJECT_OR_COLUMN'
            THEN OBJECT_SCHEMA_NAME(P.major_id)
                 + N'.' + OBJECT_NAME(P.major_id)
        WHEN P.class_desc = N'SCHEMA'
            THEN N'SCHEMA::' + SCHEMA_NAME(P.major_id)
        WHEN P.class_desc = N'DATABASE'
            THEN DB_NAME()
        ELSE P.class_desc
    END AS Objeto
FROM sys.database_role_members AS RM
INNER JOIN sys.database_principals AS R
    ON RM.role_principal_id = R.principal_id
INNER JOIN sys.database_principals AS U
    ON RM.member_principal_id = U.principal_id
INNER JOIN sys.database_permissions AS P
    ON P.grantee_principal_id = R.principal_id
WHERE R.name IN (N'rol_inventario', N'rol_consulta_remota')
ORDER BY R.name, Objeto, Permiso;
GO


/*-----------------------------------------------------------------------------
  14. Matriz de permisos efectivos: operador de ventas
-----------------------------------------------------------------------------*/
USE TechNova_Central;
GO

EXECUTE AS USER = N'usuario_operador_ventas';

SELECT
    USER_NAME() AS Usuario,
    V.Objeto,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'SELECT') = 1,
        N'Sí', N'No') AS Consultar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'INSERT') = 1,
        N'Sí', N'No') AS Insertar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'UPDATE') = 1,
        N'Sí', N'No') AS Actualizar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'DELETE') = 1,
        N'Sí', N'No') AS Eliminar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'ALTER') = 1,
        N'Sí', N'No') AS AlterarEstructura
FROM
(
    VALUES
        (N'comercial.Clientes'),
        (N'ventas.Pedidos'),
        (N'ventas.DetallePedido')
) AS V(Objeto);

REVERT;
GO


/*-----------------------------------------------------------------------------
  15. Matriz de permisos efectivos: operador de inventario
-----------------------------------------------------------------------------*/
USE TechNova_Bodega;
GO

EXECUTE AS USER = N'usuario_operador_inventario';

SELECT
    USER_NAME() AS Usuario,
    V.Objeto,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'SELECT') = 1,
        N'Sí', N'No') AS Consultar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'INSERT') = 1,
        N'Sí', N'No') AS Insertar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'UPDATE') = 1,
        N'Sí', N'No') AS Actualizar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'DELETE') = 1,
        N'Sí', N'No') AS Eliminar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'ALTER') = 1,
        N'Sí', N'No') AS AlterarEstructura
FROM
(
    VALUES
        (N'inventario.Productos'),
        (N'inventario.MovimientosInventario')
) AS V(Objeto);

REVERT;
GO


/*-----------------------------------------------------------------------------
  16. Matriz de permisos efectivos: consulta remota
-----------------------------------------------------------------------------*/
USE TechNova_Bodega;
GO

EXECUTE AS USER = N'usuario_consulta_remota';

SELECT
    USER_NAME() AS Usuario,
    V.Objeto,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'SELECT') = 1,
        N'Sí', N'No') AS Consultar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'INSERT') = 1,
        N'Sí', N'No') AS Insertar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'UPDATE') = 1,
        N'Sí', N'No') AS Actualizar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'DELETE') = 1,
        N'Sí', N'No') AS Eliminar,
    IIF(HAS_PERMS_BY_NAME(V.Objeto, N'OBJECT', N'ALTER') = 1,
        N'Sí', N'No') AS AlterarEstructura
FROM
(
    VALUES
        (N'inventario.Productos'),
        (N'inventario.MovimientosInventario')
) AS V(Objeto);

REVERT;
GO


/*=============================================================================
  PARTE IV. PRUEBAS DE PERMISOS Y MÍNIMO PRIVILEGIO
=============================================================================*/

/*-----------------------------------------------------------------------------
  17. Operaciones permitidas para el operador de ventas
-----------------------------------------------------------------------------*/
USE TechNova_Central;
GO

EXECUTE AS USER = N'usuario_operador_ventas';

SELECT
    USER_NAME() AS UsuarioContexto,
    ClienteID,
    RazonSocial,
    Ciudad
FROM comercial.Clientes;

INSERT INTO ventas.Pedidos
    (ClienteID, FechaPedido, Estado, Total)
VALUES
    (1, CONVERT(DATE, GETDATE()), N'Pendiente', 25.00);

DECLARE @PedidoPruebaID INT = SCOPE_IDENTITY();

INSERT INTO ventas.DetallePedido
    (PedidoID, ProductoID, Cantidad, PrecioUnitario)
VALUES
    (@PedidoPruebaID, 4, 1, 25.00);

SELECT
    USER_NAME() AS UsuarioContexto,
    PedidoID,
    ClienteID,
    FechaPedido,
    Estado,
    Total
FROM ventas.Pedidos
WHERE PedidoID = @PedidoPruebaID;

REVERT;
GO


/*-----------------------------------------------------------------------------
  18. Operación estructural denegada al operador de ventas
-----------------------------------------------------------------------------*/
USE TechNova_Central;
GO

EXECUTE AS USER = N'usuario_operador_ventas';

PRINT N'Usuario de prueba: ' + USER_NAME();

ALTER TABLE ventas.DetallePedido
ADD ColumnaPrueba INT NULL;

REVERT;
GO

-- Limpieza preventiva ejecutada nuevamente como administrador.
IF COL_LENGTH(N'ventas.DetallePedido', N'ColumnaPrueba') IS NOT NULL
BEGIN
    ALTER TABLE ventas.DetallePedido
    DROP COLUMN ColumnaPrueba;
END;
GO


/*-----------------------------------------------------------------------------
  19. Operaciones permitidas para el operador de inventario
-----------------------------------------------------------------------------*/
USE TechNova_Bodega;
GO

EXECUTE AS USER = N'usuario_operador_inventario';

SELECT
    USER_NAME() AS UsuarioContexto,
    ProductoID,
    NombreProducto,
    Stock
FROM inventario.Productos;

INSERT INTO inventario.MovimientosInventario
    (ProductoID, FechaMovimiento, TipoMovimiento, Cantidad, Referencia)
VALUES
    (1, SYSDATETIME(), N'Salida', 1, N'PRUEBA-PERMISOS');

DECLARE @MovimientoPruebaID INT = SCOPE_IDENTITY();

SELECT
    USER_NAME() AS UsuarioContexto,
    MovimientoID,
    ProductoID,
    FechaMovimiento,
    TipoMovimiento,
    Cantidad,
    Referencia
FROM inventario.MovimientosInventario
WHERE MovimientoID = @MovimientoPruebaID;

REVERT;
GO


/*-----------------------------------------------------------------------------
  20. Operación estructural denegada al operador de inventario
-----------------------------------------------------------------------------*/
USE TechNova_Bodega;
GO

EXECUTE AS USER = N'usuario_operador_inventario';

PRINT N'Usuario de prueba: ' + USER_NAME();

ALTER TABLE inventario.Productos
ADD ColumnaPrueba INT NULL;

REVERT;
GO

-- Limpieza preventiva ejecutada como administrador.
IF COL_LENGTH(N'inventario.Productos', N'ColumnaPrueba') IS NOT NULL
BEGIN
    ALTER TABLE inventario.Productos
    DROP COLUMN ColumnaPrueba;
END;
GO


/*-----------------------------------------------------------------------------
  21. SELECT permitido para la cuenta de consulta remota
-----------------------------------------------------------------------------*/
USE TechNova_Bodega;
GO

EXECUTE AS USER = N'usuario_consulta_remota';

SELECT
    USER_NAME() AS UsuarioContexto,
    ProductoID,
    NombreProducto,
    Categoria,
    PrecioVenta,
    Stock
FROM inventario.Productos;

REVERT;
GO


/*-----------------------------------------------------------------------------
  22. INSERT, UPDATE y DELETE denegados a la consulta remota
  Los errores de permisos son el resultado esperado de esta prueba.
-----------------------------------------------------------------------------*/
USE TechNova_Bodega;
GO

EXECUTE AS USER = N'usuario_consulta_remota';

PRINT N'Usuario de prueba: ' + USER_NAME();

INSERT INTO inventario.Productos
    (NombreProducto, Categoria, PrecioVenta, Stock, StockMinimo)
VALUES
    (N'PRUEBA REMOTA', N'Prueba', 10.00, 1, 1);

UPDATE inventario.Productos
SET PrecioVenta = 999.00
WHERE ProductoID = 999999;

DELETE FROM inventario.Productos
WHERE ProductoID = 999999;

REVERT;
GO

-- Esta limpieza se ejecuta como administrador por precaución.
DELETE FROM inventario.Productos
WHERE NombreProducto = N'PRUEBA REMOTA';
GO


/*=============================================================================
  PARTE V. INTEROPERABILIDAD Y SERVIDOR ENLAZADO
=============================================================================*/

/*-----------------------------------------------------------------------------
  23. Creación del servidor enlazado
  Ejecutar en la instancia Central con una cuenta administradora.
-----------------------------------------------------------------------------*/
USE master;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.servers
    WHERE name = N'LS_TECHNOVA_BODEGA'
)
BEGIN
    EXEC master.dbo.sp_addlinkedserver
        @server     = N'LS_TECHNOVA_BODEGA',
        @srvproduct = N'',
        @provider   = N'MSOLEDBSQL',
        @datasrc    = N'$(ServidorBodega)',
        @catalog    = N'TechNova_Bodega';
END;
GO

-- Se elimina el mapeo general para evitar accesos no controlados.
BEGIN TRY
    EXEC master.dbo.sp_droplinkedsrvlogin
        @rmtsrvname = N'LS_TECHNOVA_BODEGA',
        @locallogin = NULL;
END TRY
BEGIN CATCH
    PRINT N'El mapeo general ya estaba eliminado.';
END CATCH;
GO

-- Solo login_operador_ventas utilizará la identidad remota configurada.
BEGIN TRY
    EXEC master.dbo.sp_droplinkedsrvlogin
        @rmtsrvname = N'LS_TECHNOVA_BODEGA',
        @locallogin = N'login_operador_ventas';
END TRY
BEGIN CATCH
    PRINT N'No existía un mapeo anterior para login_operador_ventas.';
END CATCH;
GO

EXEC master.dbo.sp_addlinkedsrvlogin
    @rmtsrvname  = N'LS_TECHNOVA_BODEGA',
    @useself     = N'False',
    @locallogin  = N'login_operador_ventas',
    @rmtuser     = N'login_consulta_remota',
    @rmtpassword = N'$(ConsultaClave)';
GO

EXEC master.dbo.sp_serveroption
    @server   = N'LS_TECHNOVA_BODEGA',
    @optname  = N'data access',
    @optvalue = N'true';
GO


/*-----------------------------------------------------------------------------
  24. Prueba de conexión al servidor enlazado
  Ejecutar conectado como login_operador_ventas en la instancia Central.
-----------------------------------------------------------------------------*/
USE TechNova_Central;
GO

EXEC master.dbo.sp_testlinkedserver N'LS_TECHNOVA_BODEGA';
GO

SELECT
    N'Conexión exitosa' AS Resultado,
    @@SERVERNAME AS InstanciaCentral,
    SUSER_SNAME() AS LoginCentral;
GO

SELECT
    ProductoID,
    NombreProducto,
    Categoria,
    PrecioVenta,
    Stock,
    StockMinimo,
    Activo
FROM [LS_TECHNOVA_BODEGA].[TechNova_Bodega].[inventario].[Productos]
ORDER BY ProductoID;
GO


/*-----------------------------------------------------------------------------
  25. Consulta distribuida de pedidos y productos
-----------------------------------------------------------------------------*/
USE TechNova_Central;
GO

SELECT
    P.PedidoID,
    P.FechaPedido,
    C.RazonSocial,
    PR.NombreProducto,
    D.Cantidad,
    D.PrecioUnitario,
    CAST(D.Cantidad * D.PrecioUnitario AS DECIMAL(12,2)) AS SubtotalLinea
FROM comercial.Clientes AS C
INNER JOIN ventas.Pedidos AS P
    ON C.ClienteID = P.ClienteID
INNER JOIN ventas.DetallePedido AS D
    ON P.PedidoID = D.PedidoID
INNER JOIN
    [LS_TECHNOVA_BODEGA].[TechNova_Bodega].[inventario].[Productos] AS PR
    ON D.ProductoID = PR.ProductoID
ORDER BY P.PedidoID, D.DetalleID;
GO


/*-----------------------------------------------------------------------------
  26. Preparación y consulta del inventario crítico
-----------------------------------------------------------------------------*/

-- Ejecutar este cambio de prueba en Bodega con una cuenta autorizada.
USE TechNova_Bodega;
GO

UPDATE inventario.Productos
SET Stock = 3
WHERE ProductoID = 8;
GO

SELECT
    ProductoID,
    NombreProducto,
    Stock,
    StockMinimo
FROM inventario.Productos
WHERE ProductoID = 8;
GO

-- Ejecutar la consulta remota en Central como login_operador_ventas.
USE TechNova_Central;
GO

SELECT
    ProductoID,
    NombreProducto,
    Categoria,
    Stock,
    StockMinimo,
    StockMinimo - Stock AS UnidadesFaltantes
FROM [LS_TECHNOVA_BODEGA].[TechNova_Bodega].[inventario].[Productos]
WHERE Stock <= StockMinimo
ORDER BY ProductoID;
GO


/*-----------------------------------------------------------------------------
  27. Creación del sinónimo para la tabla remota de productos
  Ejecutar en Central con una cuenta autorizada para crear objetos.
-----------------------------------------------------------------------------*/
USE TechNova_Central;
GO

IF SCHEMA_ID(N'integracion') IS NULL
BEGIN
    EXEC(N'CREATE SCHEMA integracion AUTHORIZATION dbo;');
END;
GO

IF OBJECT_ID(N'integracion.ProductosBodega', N'SN') IS NULL
BEGIN
    EXEC
    (
        N'CREATE SYNONYM integracion.ProductosBodega
          FOR [LS_TECHNOVA_BODEGA].[TechNova_Bodega].[inventario].[Productos];'
    );
END;
GO

GRANT SELECT
ON OBJECT::integracion.ProductosBodega
TO rol_ventas;
GO

-- Evidencia del sinónimo creado.
SELECT
    SCHEMA_NAME(schema_id) AS Esquema,
    name AS Sinonimo,
    base_object_name AS ObjetoRemoto
FROM sys.synonyms
WHERE name = N'ProductosBodega';
GO


/*-----------------------------------------------------------------------------
  28. Comparación: referencia de cuatro partes y sinónimo
-----------------------------------------------------------------------------*/

-- Consulta utilizando el nombre completo del servidor enlazado.
SELECT
    ProductoID,
    NombreProducto,
    Categoria,
    Stock,
    StockMinimo
FROM [LS_TECHNOVA_BODEGA].[TechNova_Bodega].[inventario].[Productos]
WHERE Stock <= StockMinimo;
GO

-- La misma consulta mediante el sinónimo creado en TechNova_Central.
SELECT
    ProductoID,
    NombreProducto,
    Categoria,
    Stock,
    StockMinimo
FROM integracion.ProductosBodega
WHERE Stock <= StockMinimo;
GO


/*=============================================================================
  PARTE VI. INTEGRIDAD Y MODELO DE RECUPERACIÓN
=============================================================================*/

/*-----------------------------------------------------------------------------
  29. Integridad y recovery model de TechNova_Central
  Ejecutar en la instancia Central.
-----------------------------------------------------------------------------*/
USE master;
GO

-- Sin NO_INFOMSGS para que se muestre el resumen de cero errores.
DBCC CHECKDB(N'TechNova_Central');
GO

SELECT
    @@SERVERNAME AS Instancia,
    name AS BaseDatos,
    recovery_model_desc AS ModeloRecuperacion
FROM sys.databases
WHERE name = N'TechNova_Central';
GO


/*-----------------------------------------------------------------------------
  30. Integridad y recovery model de TechNova_Bodega
  Ejecutar en la instancia Bodega.
-----------------------------------------------------------------------------*/
USE master;
GO

-- Sin NO_INFOMSGS para que se muestre el resumen de cero errores.
DBCC CHECKDB(N'TechNova_Bodega');
GO

SELECT
    @@SERVERNAME AS Instancia,
    name AS BaseDatos,
    recovery_model_desc AS ModeloRecuperacion
FROM sys.databases
WHERE name = N'TechNova_Bodega';
GO


/*=============================================================================
  FIN DEL SCRIPT
=============================================================================*/
