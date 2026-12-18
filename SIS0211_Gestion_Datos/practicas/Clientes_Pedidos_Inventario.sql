/*
Administración y Gestión de Bases de Datos
Documentación, auditoría y control de inventario
Rolando Enrique Mayorga Mena

Abrir el archivo en SSMS y ejecutar los apartados 00 a 17 en orden.
Se trabaja en Pagos y se conserva la tabla PAGOS del examen.
Usar la misma ventana durante toda la práctica para comparar el control inicial y final.
Seleccionar cada apartado completo, incluidos sus GO y ROLLBACK.
En 06A y 06B, abrir el enlace XML de resultados para consultar el plan real.
Las lecturas y los tiempos se muestran en Messages.
*/

/* INICIO 00 | Contexto y control de los pagos del examen */
IF DB_ID(N'Pagos') IS NULL THROW 53000,'No existe la base Pagos del examen.',1;
GO
USE Pagos;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF OBJECT_ID(N'dbo.PAGOS',N'U') IS NULL THROW 53001,'No existe dbo.PAGOS.',1;
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DROP TABLE IF EXISTS #ControlPagos;
CREATE TABLE #ControlPagos(Filas BIGINT NOT NULL,Total DECIMAL(38,4) NULL);
INSERT #ControlPagos SELECT COUNT_BIG(*),SUM(CONVERT(DECIMAL(38,4),IMPORTEPAGO)) FROM dbo.PAGOS;
SELECT DB_NAME() AS BaseActiva,Filas AS PagosAntes,Total AS ImporteAntes FROM #ControlPagos;
-- Captura 00: contexto y valores iniciales de los pagos.
/* FIN 00 */
GO

/* INICIO 01 | Actividades 1 y 2: modelo relacional y datos base */
USE Pagos;
GO
IF OBJECT_ID(N'dbo.clientes',N'U') IS NULL
    CREATE TABLE dbo.clientes
    (id_cliente INT PRIMARY KEY,nombres VARCHAR(80) NOT NULL,apellidos VARCHAR(80) NOT NULL,
     correo VARCHAR(120) NULL,telefono VARCHAR(20) NULL);
IF COL_LENGTH(N'dbo.clientes',N'nombres') IS NULL OR COL_LENGTH(N'dbo.clientes',N'apellidos') IS NULL
    THROW 53003,'La tabla clientes existente tiene otra estructura.',1;
IF OBJECT_ID(N'dbo.pedidos',N'U') IS NULL
    CREATE TABLE dbo.pedidos
    (id_pedido INT PRIMARY KEY,fecha_pedido DATE NOT NULL,monto_total DECIMAL(12,2) NOT NULL,
     id_cliente INT NOT NULL,
     CONSTRAINT FK_pedidos_clientes FOREIGN KEY(id_cliente) REFERENCES dbo.clientes(id_cliente));

IF NOT EXISTS(SELECT 1 FROM dbo.clientes WHERE id_cliente=1)
    INSERT dbo.clientes VALUES(1,'Juan','Pérez','juan@ejemplo.com','8888-1111');
IF NOT EXISTS(SELECT 1 FROM dbo.clientes WHERE id_cliente=2)
    INSERT dbo.clientes VALUES(2,'María','López','maria@ejemplo.com','8888-2222');
IF NOT EXISTS(SELECT 1 FROM dbo.clientes WHERE id_cliente=3)
    INSERT dbo.clientes VALUES(3,'Ana','García','ana@ejemplo.com','8888-3333');
IF NOT EXISTS(SELECT 1 FROM dbo.pedidos WHERE id_pedido=101)
    INSERT dbo.pedidos VALUES(101,'20260420',1500.00,1);
IF NOT EXISTS(SELECT 1 FROM dbo.pedidos WHERE id_pedido=102)
    INSERT dbo.pedidos VALUES(102,'20260421',800.00,1);
IF NOT EXISTS(SELECT 1 FROM dbo.pedidos WHERE id_pedido=103)
    INSERT dbo.pedidos VALUES(103,'20260422',2250.00,2);
SELECT * FROM dbo.clientes ORDER BY id_cliente;
SELECT * FROM dbo.pedidos ORDER BY id_pedido;
SELECT fk.name AS ClaveForanea,OBJECT_NAME(fk.referenced_object_id) AS TablaPadre,
       COL_NAME(fc.referenced_object_id,fc.referenced_column_id) AS ClavePadre,
       OBJECT_NAME(fk.parent_object_id) AS TablaHija,
       COL_NAME(fc.parent_object_id,fc.parent_column_id) AS ColumnaHija,
       '1 a N' AS Cardinalidad,fk.delete_referential_action_desc AS ReglaBorrado
FROM sys.foreign_keys fk JOIN sys.foreign_key_columns fc ON fc.constraint_object_id=fk.object_id
WHERE fk.parent_object_id=OBJECT_ID(N'dbo.pedidos');
-- Captura 01: tres clientes, tres pedidos y relación 1 a N.
-- Para mostrarla en SSMS: Pagos > Database Diagrams > New Database Diagram;
-- seleccionar clientes y pedidos.
/* FIN 01 */
GO

/* INICIO 02 | Diccionario completo y metadatos */
USE Pagos;
GO
DECLARE @D TABLE(n INT IDENTITY,Tabla SYSNAME,Columna SYSNAME,Descripcion NVARCHAR(500));
INSERT @D(Tabla,Columna,Descripcion) VALUES
('clientes','id_cliente',N'Identificador único del cliente. Clave primaria obligatoria.'),
('clientes','nombres',N'Nombres del cliente; dato obligatorio.'),
('clientes','apellidos',N'Apellidos del cliente; dato obligatorio.'),
('clientes','correo',N'Correo de contacto; admite NULL.'),
('clientes','telefono',N'Teléfono de contacto; admite NULL. Sus cambios se auditan.'),
('pedidos','id_pedido',N'Identificador único del pedido. Clave primaria obligatoria.'),
('pedidos','fecha_pedido',N'Fecha del pedido; dato obligatorio.'),
('pedidos','monto_total',N'Importe del pedido con dos decimales; el trigger impide valores negativos.'),
('pedidos','id_cliente',N'Cliente del pedido. FK obligatoria hacia clientes.id_cliente.');
DECLARE @n INT=1,@Tabla SYSNAME,@Col SYSNAME,@Texto NVARCHAR(500),@Obj INT;
WHILE @n<=9
BEGIN
    SELECT @Tabla=Tabla,@Col=Columna,@Texto=Descripcion FROM @D WHERE n=@n;
    SET @Obj=OBJECT_ID(N'dbo.'+@Tabla);
    IF EXISTS(SELECT 1 FROM sys.extended_properties WHERE class=1 AND major_id=@Obj
              AND minor_id=COLUMNPROPERTY(@Obj,@Col,'ColumnId') AND name=N'MS_Description')
        EXEC sys.sp_updateextendedproperty @name=N'MS_Description',@value=@Texto,
          @level0type=N'SCHEMA',@level0name=N'dbo',@level1type=N'TABLE',@level1name=@Tabla,
          @level2type=N'COLUMN',@level2name=@Col;
    ELSE
        EXEC sys.sp_addextendedproperty @name=N'MS_Description',@value=@Texto,
          @level0type=N'SCHEMA',@level0name=N'dbo',@level1type=N'TABLE',@level1name=@Tabla,
          @level2type=N'COLUMN',@level2name=@Col;
    SET @n+=1;
END;
SELECT t.name AS Tabla,c.column_id AS Orden,c.name AS Columna,
       CASE WHEN ty.name='varchar' THEN ty.name+'('+CONVERT(VARCHAR(5),c.max_length)+')'
            WHEN ty.name='decimal' THEN ty.name+'('+CONVERT(VARCHAR(3),c.[precision])+','+
                 CONVERT(VARCHAR(3),c.[scale])+')' ELSE ty.name END AS TipoCompleto,
       c.max_length AS LongitudBytes,c.is_nullable AS PermiteNulos,
       CASE WHEN EXISTS(SELECT 1 FROM sys.indexes ix JOIN sys.index_columns ic
                         ON ic.object_id=ix.object_id AND ic.index_id=ix.index_id
                         WHERE ix.object_id=c.object_id AND ix.is_primary_key=1
                           AND ic.column_id=c.column_id) THEN 1 ELSE 0 END AS EsPK,
       CASE WHEN EXISTS(SELECT 1 FROM sys.foreign_key_columns fc
                         WHERE fc.parent_object_id=c.object_id
                           AND fc.parent_column_id=c.column_id) THEN 1 ELSE 0 END AS EsFK,
       CONVERT(NVARCHAR(500),ep.value) AS Descripcion
FROM sys.tables t JOIN sys.columns c ON c.object_id=t.object_id
JOIN sys.types ty ON ty.user_type_id=c.user_type_id
LEFT JOIN sys.extended_properties ep ON ep.class=1 AND ep.major_id=c.object_id
 AND ep.minor_id=c.column_id AND ep.name=N'MS_Description'
WHERE t.schema_id=SCHEMA_ID(N'dbo') AND t.name IN ('clientes','pedidos')
ORDER BY t.name,c.column_id;
-- Captura 02: las nueve columnas, su significado, nulabilidad y claves.
/* FIN 02 */
GO

/* INICIO 03 | Actividad 1: comprobación de la clave foránea */
USE Pagos;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
IF EXISTS(SELECT 1 FROM dbo.clientes WHERE id_cliente=999999)
 OR EXISTS(SELECT 1 FROM dbo.pedidos WHERE id_pedido=999999)
    THROW 53004,'Los identificadores reservados de prueba ya existen.',1;
DECLARE @Capturado BIT=0;
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT dbo.pedidos VALUES(999999,'20260423',100.00,999999);
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>547 THROW;
    SET @Capturado=1;
    SELECT ERROR_NUMBER() AS ErrorFKEsperado,ERROR_MESSAGE() AS Mensaje;
END CATCH;
IF @Capturado=0 THROW 53005,'La FK no rechazó el cliente inexistente.',1;
SELECT COUNT(*) AS PedidosInvalidosRestantes,@@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.pedidos WHERE id_pedido=999999;
-- Captura 03: error 547, pedido no insertado y cero transacciones abiertas.
/* FIN 03 */
GO

/* INICIO 04 | Actividad 3: auditoría manual y trigger de pedidos */
USE Pagos;
GO
IF OBJECT_ID(N'dbo.auditoria_pedidos',N'U') IS NULL
    CREATE TABLE dbo.auditoria_pedidos
    (id_auditoria INT IDENTITY PRIMARY KEY,id_pedido INT NOT NULL,accion VARCHAR(15) NOT NULL,
     fecha_cambio DATETIME2 NOT NULL DEFAULT SYSDATETIME(),usuario VARCHAR(128) NOT NULL);
IF NOT EXISTS(SELECT 1 FROM dbo.auditoria_pedidos WHERE id_pedido=101 AND accion='EJEMPLO')
    INSERT dbo.auditoria_pedidos(id_pedido,accion,usuario) VALUES(101,'EJEMPLO',SUSER_SNAME());
SELECT * FROM dbo.auditoria_pedidos WHERE accion='EJEMPLO';
GO
CREATE OR ALTER TRIGGER dbo.trg_auditoria_pedidos
ON dbo.pedidos AFTER INSERT,UPDATE,DELETE
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.auditoria_pedidos(id_pedido,accion,usuario)
    SELECT i.id_pedido,CASE WHEN d.id_pedido IS NULL THEN 'INSERT' ELSE 'UPDATE' END,SUSER_SNAME()
    FROM inserted i LEFT JOIN deleted d ON d.id_pedido=i.id_pedido;
    INSERT dbo.auditoria_pedidos(id_pedido,accion,usuario)
    SELECT d.id_pedido,'DELETE',SUSER_SNAME() FROM deleted d
    LEFT JOIN inserted i ON i.id_pedido=d.id_pedido WHERE i.id_pedido IS NULL;
END;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
IF EXISTS(SELECT 1 FROM dbo.pedidos WHERE id_pedido=104)
    THROW 53006,'El pedido de prueba 104 ya existe.',1;
DECLARE @Antes INT=(SELECT ISNULL(MAX(id_auditoria),0) FROM dbo.auditoria_pedidos);
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT dbo.pedidos VALUES(104,'20260423',1000.00,3);
    UPDATE dbo.pedidos SET monto_total=1200.00 WHERE id_pedido=104;
    DELETE dbo.pedidos WHERE id_pedido=104;
    SELECT * FROM dbo.auditoria_pedidos WHERE id_auditoria>@Antes ORDER BY id_auditoria;
    IF (SELECT COUNT(*) FROM dbo.auditoria_pedidos WHERE id_auditoria>@Antes)<>3
        THROW 53007,'Se esperaban tres eventos de auditoría del pedido.',1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT COUNT(*) AS PedidoPruebaRestante FROM dbo.pedidos WHERE id_pedido=104;
-- Captura 04: EJEMPLO manual y tres eventos reales INSERT/UPDATE/DELETE.
/* FIN 04 */
GO

/* INICIO 05 | Cambios de teléfono y procesamiento de dos clientes */
USE Pagos;
GO
IF OBJECT_ID(N'dbo.auditoria_telefono_clientes',N'U') IS NULL
    CREATE TABLE dbo.auditoria_telefono_clientes
    (id_auditoria INT IDENTITY PRIMARY KEY,id_cliente INT NOT NULL,
     telefono_anterior VARCHAR(20) NULL,telefono_nuevo VARCHAR(20) NULL,
     fecha_cambio DATETIME2 NOT NULL DEFAULT SYSDATETIME(),usuario VARCHAR(128) NOT NULL);
GO
CREATE OR ALTER TRIGGER dbo.trg_cambio_telefono
ON dbo.clientes AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.auditoria_telefono_clientes(id_cliente,telefono_anterior,telefono_nuevo,usuario)
    SELECT i.id_cliente,d.telefono,i.telefono,SUSER_SNAME()
    FROM inserted i JOIN deleted d ON i.id_cliente=d.id_cliente
    WHERE i.telefono<>d.telefono OR (i.telefono IS NULL AND d.telefono IS NOT NULL)
       OR (i.telefono IS NOT NULL AND d.telefono IS NULL);
END;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DECLARE @Antes INT=(SELECT ISNULL(MAX(id_auditoria),0) FROM dbo.auditoria_telefono_clientes);
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.clientes SET correo='juan.nuevo@ejemplo.com' WHERE id_cliente=1;
    SELECT COUNT(*) AS CambiosTelefonoPorActualizarCorreo
    FROM dbo.auditoria_telefono_clientes WHERE id_auditoria>@Antes;
    IF EXISTS(SELECT 1 FROM dbo.auditoria_telefono_clientes WHERE id_auditoria>@Antes)
        THROW 53008,'El cambio de correo no debía generar auditoría de teléfono.',1;
    UPDATE dbo.clientes
    SET telefono=CASE id_cliente WHEN 1 THEN '8888-9999' WHEN 2 THEN '8888-8888' END
    WHERE id_cliente IN(1,2);
    SELECT * FROM dbo.auditoria_telefono_clientes WHERE id_auditoria>@Antes ORDER BY id_cliente;
    IF (SELECT COUNT(*) FROM dbo.auditoria_telefono_clientes WHERE id_auditoria>@Antes)<>2
        THROW 53009,'Se esperaban dos teléfonos auditados.',1;
    UPDATE dbo.clientes SET telefono=telefono WHERE id_cliente IN(1,2);
    SELECT COUNT(*) AS CambiosTotalesTrasRepetirElMismoValor
    FROM dbo.auditoria_telefono_clientes WHERE id_auditoria>@Antes;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
-- Captura 05: correo = 0; teléfonos de dos clientes = 2; mismos valores no agregan filas.
/* FIN 05 */
GO

/* INICIO 06A | Índices: plan real sin el índice de cliente */
USE Pagos;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
BEGIN TRY
    BEGIN TRANSACTION;
    -- Solo se retira temporalmente el índice de esta práctica, si ya existe.
    IF EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.pedidos')
               AND name=N'IX_pedidos_id_cliente')
        DROP INDEX IX_pedidos_id_cliente ON dbo.pedidos;
    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    SET STATISTICS XML ON;
    SELECT * FROM dbo.pedidos WHERE id_cliente=1 OPTION(RECOMPILE);
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    SET STATISTICS TIME OFF;
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
-- Captura 06A: abrir el enlace XML para ver el plan real; registrar IO/TIME de Messages.
/* FIN 06A */
GO

/* INICIO 06B | Índices: plan real después de crear el índice */
USE Pagos;
GO
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.pedidos')
               AND name=N'IX_pedidos_id_cliente')
    CREATE INDEX IX_pedidos_id_cliente ON dbo.pedidos(id_cliente);
SELECT name,type_desc,is_unique FROM sys.indexes
WHERE object_id=OBJECT_ID(N'dbo.pedidos') AND name=N'IX_pedidos_id_cliente';
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
SET STATISTICS XML ON;
SELECT * FROM dbo.pedidos WHERE id_cliente=1 OPTION(RECOMPILE);
SET STATISTICS XML OFF;
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
-- Captura 06B: mismo resultado; el optimizador puede preferir Scan con tres filas.
-- No se fuerza el índice ni se deduce una mejora solo por crearlo.
/* FIN 06B */
GO

/* INICIO 07 | Actividad 4: vista de clientes y pedidos */
USE Pagos;
GO
CREATE OR ALTER VIEW dbo.vw_ClientesPedidos
AS
SELECT c.id_cliente,c.nombres,c.apellidos,c.correo,c.telefono,
       p.id_pedido,p.fecha_pedido,p.monto_total
FROM dbo.clientes c LEFT JOIN dbo.pedidos p ON p.id_cliente=c.id_cliente;
GO
SELECT * FROM dbo.vw_ClientesPedidos ORDER BY id_cliente,id_pedido;
-- Captura 07: cliente 1 con dos pedidos, cliente 2 con uno y cliente 3 sin pedido.
-- La vista incluye clientes que todavía no tienen pedidos.
/* FIN 07 */
GO

/* INICIO 08 | Actividad 5: auditoría por evento multifila */
USE Pagos;
GO
IF OBJECT_ID(N'dbo.HistorialEventos',N'U') IS NULL
    CREATE TABLE dbo.HistorialEventos
    (AuditoriaID BIGINT IDENTITY PRIMARY KEY,Tabla SYSNAME NOT NULL,Operacion VARCHAR(10) NOT NULL,
     Usuario SYSNAME NOT NULL,Fecha DATETIME2 NOT NULL,FilasAfectadas INT NOT NULL);
GO
CREATE OR ALTER TRIGGER dbo.trg_EventosPedidos
ON dbo.pedidos AFTER INSERT,UPDATE,DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ni INT=(SELECT COUNT(*) FROM inserted),@nd INT=(SELECT COUNT(*) FROM deleted);
    IF @ni=0 AND @nd=0 RETURN;
    INSERT dbo.HistorialEventos(Tabla,Operacion,Usuario,Fecha,FilasAfectadas)
    SELECT 'pedidos',CASE WHEN @ni>0 AND @nd>0 THEN 'UPDATE'
                         WHEN @ni>0 THEN 'INSERT' ELSE 'DELETE' END,
           SUSER_SNAME(),SYSDATETIME(),CASE WHEN @ni>0 THEN @ni ELSE @nd END;
END;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DECLARE @Antes BIGINT=(SELECT ISNULL(MAX(AuditoriaID),0) FROM dbo.HistorialEventos),
        @Detalle INT=(SELECT ISNULL(MAX(id_auditoria),0) FROM dbo.auditoria_pedidos);
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.pedidos SET monto_total=monto_total+10 WHERE id_cliente=1;
    SELECT id_pedido,monto_total FROM dbo.pedidos WHERE id_cliente=1 ORDER BY id_pedido;
    SELECT * FROM dbo.HistorialEventos WHERE AuditoriaID>@Antes;
    SELECT * FROM dbo.auditoria_pedidos WHERE id_auditoria>@Detalle;
    IF (SELECT COUNT(*) FROM dbo.HistorialEventos WHERE AuditoriaID>@Antes AND FilasAfectadas=2)<>1
     OR (SELECT COUNT(*) FROM dbo.auditoria_pedidos WHERE id_auditoria>@Detalle)<>2
        THROW 53010,'La auditoría multifila no coincide con los dos pedidos.',1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
-- Captura 08: un evento con FilasAfectadas=2 y dos registros de detalle.
/* FIN 08 */
GO

/* INICIO 09 | Actividad 6: monto negativo y reversión */
USE Pagos;
GO
CREATE OR ALTER TRIGGER dbo.trg_ValidarMontoPedido
ON dbo.pedidos AFTER INSERT,UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS(SELECT 1 FROM inserted WHERE monto_total<0)
        THROW 50001,'El monto del pedido no puede ser negativo.',1;
END;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DECLARE @Antes DECIMAL(12,2)=(SELECT monto_total FROM dbo.pedidos WHERE id_pedido=101),
        @Hist INT=(SELECT COUNT(*) FROM dbo.HistorialEventos),
        @Aud INT=(SELECT COUNT(*) FROM dbo.auditoria_pedidos),@Capturado BIT=0;
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.pedidos SET monto_total=-1 WHERE id_pedido=101;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>50001 THROW;
    SET @Capturado=1;
    SELECT ERROR_NUMBER() AS ErrorEsperado,ERROR_MESSAGE() AS Mensaje;
END CATCH;
IF @Capturado=0 THROW 53011,'No se rechazó el monto negativo.',1;
SELECT @Antes AS MontoAntes,monto_total AS MontoDespues,
       (SELECT COUNT(*) FROM dbo.HistorialEventos)-@Hist AS EventosPersistentes,
       (SELECT COUNT(*) FROM dbo.auditoria_pedidos)-@Aud AS AuditoriasPersistentes,
       @@TRANCOUNT AS TransaccionesAbiertas FROM dbo.pedidos WHERE id_pedido=101;
IF (SELECT monto_total FROM dbo.pedidos WHERE id_pedido=101)<>@Antes
 OR (SELECT COUNT(*) FROM dbo.HistorialEventos)<>@Hist
 OR (SELECT COUNT(*) FROM dbo.auditoria_pedidos)<>@Aud
    THROW 53012,'La operación inválida dejó cambios parciales.',1;
-- Captura 09: error 50001, monto conservado y cero cambios persistentes.
/* FIN 09 */
GO

/* INICIO 10 | Actividad 7: inspección de triggers */
USE Pagos;
GO
SELECT t.name AS NombreTrigger,OBJECT_SCHEMA_NAME(t.parent_id) AS Esquema,
       OBJECT_NAME(t.parent_id) AS TablaAsociada,t.is_disabled AS Deshabilitado,
       e.type_desc AS EventoDML,t.is_instead_of_trigger AS EsInsteadOf
FROM sys.triggers t LEFT JOIN sys.trigger_events e ON e.object_id=t.object_id
WHERE t.parent_class=1 AND t.is_ms_shipped=0
ORDER BY Esquema,TablaAsociada,t.name,EventoDML;
-- Captura 10: cuatro triggers base activos; el de inventario se crea en 11.
/* FIN 10 */
GO

/* INICIO 11 | Reto integrador: tablas, UDF, procedimiento y trigger */
USE Pagos;
GO
IF OBJECT_ID(N'dbo.Producto',N'U') IS NULL
    CREATE TABLE dbo.Producto
    (ProductoID INT PRIMARY KEY,Nombre VARCHAR(100) NOT NULL,StockActual INT NOT NULL,
     StockMinimo INT NOT NULL,CONSTRAINT CK_Producto_Stock CHECK(StockActual>=0),
     CONSTRAINT CK_Producto_Minimo CHECK(StockMinimo>=0));
IF OBJECT_ID(N'dbo.AjusteInventario',N'U') IS NULL
    CREATE TABLE dbo.AjusteInventario
    (AjusteID BIGINT IDENTITY PRIMARY KEY,ProductoID INT NOT NULL,Cantidad INT NOT NULL,
     Motivo VARCHAR(200) NOT NULL,Fecha DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
     CONSTRAINT FK_Ajuste_Producto FOREIGN KEY(ProductoID) REFERENCES dbo.Producto(ProductoID),
     CONSTRAINT CK_Ajuste_Cantidad CHECK(Cantidad<>0));
IF OBJECT_ID(N'dbo.AuditoriaStock',N'U') IS NULL
    CREATE TABLE dbo.AuditoriaStock
    (AuditoriaID BIGINT IDENTITY PRIMARY KEY,ProductoID INT NOT NULL,
     StockAnterior INT NOT NULL,StockNuevo INT NOT NULL,Fecha DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
     CONSTRAINT FK_AuditoriaStock_Producto FOREIGN KEY(ProductoID) REFERENCES dbo.Producto(ProductoID));
IF OBJECT_ID(N'dbo.AlertaMerma',N'U') IS NULL
    CREATE TABLE dbo.AlertaMerma
    (AlertaID BIGINT IDENTITY PRIMARY KEY,ProductoID INT NOT NULL,StockResultante INT NOT NULL,
     Fecha DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
     CONSTRAINT FK_AlertaMerma_Producto FOREIGN KEY(ProductoID) REFERENCES dbo.Producto(ProductoID));
IF NOT EXISTS(SELECT 1 FROM dbo.Producto WHERE ProductoID=101)
    INSERT dbo.Producto VALUES(101,'Resistencias',20,10);
IF NOT EXISTS(SELECT 1 FROM dbo.Producto WHERE ProductoID=102)
    INSERT dbo.Producto VALUES(102,'Sensores',30,8);
IF NOT EXISTS(SELECT 1 FROM dbo.Producto WHERE ProductoID=103)
    INSERT dbo.Producto VALUES(103,'Microcontroladores',12,5);
IF EXISTS(SELECT 1 FROM dbo.Producto
           WHERE (ProductoID=101 AND (StockActual<>20 OR StockMinimo<>10))
              OR (ProductoID=102 AND (StockActual<>30 OR StockMinimo<>8))
              OR (ProductoID=103 AND (StockActual<>12 OR StockMinimo<>5)))
    THROW 53013,'Los productos de prueba tienen otros saldos. No se modificaron.',1;
GO
CREATE OR ALTER FUNCTION dbo.ufn_StockBajoMinimo(@StockActual INT,@StockMinimo INT)
RETURNS BIT WITH SCHEMABINDING
AS
BEGIN
    RETURN CASE WHEN @StockActual<@StockMinimo THEN 1 ELSE 0 END;
END;
GO
CREATE OR ALTER TRIGGER dbo.trg_AjusteInventario
ON dbo.AjusteInventario AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS(SELECT 1 FROM inserted) RETURN;

    -- Materializar permite reutilizar el conjunto en más de una sentencia.
    DECLARE @Mov TABLE(ProductoID INT PRIMARY KEY,Delta BIGINT NOT NULL);
    INSERT @Mov SELECT ProductoID,SUM(CONVERT(BIGINT,Cantidad)) FROM inserted GROUP BY ProductoID;
    DECLARE @Resultado TABLE(ProductoID INT PRIMARY KEY,Anterior INT,Nuevo INT);

    -- Un solo UPDATE procesa cada producto una vez. El predicado y los
    -- bloqueos protegen el saldo frente a escrituras concurrentes.
    UPDATE p WITH(UPDLOCK,HOLDLOCK)
    SET StockActual=CONVERT(INT,CONVERT(BIGINT,p.StockActual)+m.Delta)
    OUTPUT inserted.ProductoID,deleted.StockActual,inserted.StockActual INTO @Resultado
    FROM dbo.Producto p JOIN @Mov m ON m.ProductoID=p.ProductoID
    WHERE CONVERT(BIGINT,p.StockActual)+m.Delta BETWEEN 0 AND 2147483647;

    IF (SELECT COUNT(*) FROM @Resultado)<>(SELECT COUNT(*) FROM @Mov)
        THROW 53021,'El ajuste produciría stock negativo o fuera del rango permitido.',1;

    INSERT dbo.AuditoriaStock(ProductoID,StockAnterior,StockNuevo)
    SELECT ProductoID,Anterior,Nuevo FROM @Resultado;
    INSERT dbo.AlertaMerma(ProductoID,StockResultante)
    SELECT r.ProductoID,r.Nuevo FROM @Resultado r
    JOIN dbo.Producto p ON p.ProductoID=r.ProductoID
    WHERE dbo.ufn_StockBajoMinimo(r.Nuevo,p.StockMinimo)=1;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RegistrarAjuste
    @ProductoID INT,@Cantidad INT,@Motivo VARCHAR(200),@NuevoAjusteID BIGINT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @TranInicial INT=@@TRANCOUNT;
    SET @NuevoAjusteID=NULL;
    BEGIN TRY
        IF @TranInicial=0 BEGIN TRANSACTION;
        ELSE SAVE TRANSACTION RegistrarAjuste;
        IF @Cantidad IS NULL OR @Cantidad=0 OR NULLIF(LTRIM(RTRIM(@Motivo)),'') IS NULL
            THROW 53020,'Indique cantidad distinta de cero y motivo.',1;
        IF NOT EXISTS(SELECT 1 FROM dbo.Producto WHERE ProductoID=@ProductoID)
            THROW 53022,'El producto no existe.',1;
        INSERT dbo.AjusteInventario(ProductoID,Cantidad,Motivo)
        VALUES(@ProductoID,@Cantidad,LTRIM(RTRIM(@Motivo)));
        SET @NuevoAjusteID=CONVERT(BIGINT,SCOPE_IDENTITY());
        IF @TranInicial=0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        SET @NuevoAjusteID=NULL;
        IF @TranInicial=0 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
        ELSE IF @TranInicial>0 AND XACT_STATE()=1 ROLLBACK TRANSACTION RegistrarAjuste;
        THROW;
    END CATCH;
END;
GO
SELECT *,dbo.ufn_StockBajoMinimo(StockActual,StockMinimo) AS BajoMinimo
FROM dbo.Producto ORDER BY ProductoID;
SELECT OBJECT_NAME(parent_object_id) AS TablaHija,OBJECT_NAME(referenced_object_id) AS TablaPadre,
       name AS ClaveForanea FROM sys.foreign_keys
WHERE parent_object_id IN(OBJECT_ID(N'dbo.AjusteInventario'),OBJECT_ID(N'dbo.AuditoriaStock'),OBJECT_ID(N'dbo.AlertaMerma'));
-- Captura 11: productos, mínimos y relaciones del modelo de inventario.
/* FIN 11 */
GO

/* INICIO 12 | Prueba 1: entrada de inventario */
USE Pagos;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DECLARE @ID BIGINT,@Aud BIGINT=(SELECT ISNULL(MAX(AuditoriaID),0) FROM dbo.AuditoriaStock),
        @Alerta BIGINT=(SELECT ISNULL(MAX(AlertaID),0) FROM dbo.AlertaMerma);
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_RegistrarAjuste 101,15,'Entrada de resistencias',@ID OUTPUT;
    SELECT @ID AS AjusteGenerado;
    SELECT *,dbo.ufn_StockBajoMinimo(StockActual,StockMinimo) AS BajoMinimo
    FROM dbo.Producto WHERE ProductoID=101;
    SELECT * FROM dbo.AuditoriaStock WHERE AuditoriaID>@Aud;
    SELECT * FROM dbo.AlertaMerma WHERE AlertaID>@Alerta;
    IF (SELECT StockActual FROM dbo.Producto WHERE ProductoID=101)<>35
       OR (SELECT COUNT(*) FROM dbo.AuditoriaStock WHERE AuditoriaID>@Aud)<>1
       OR (SELECT COUNT(*) FROM dbo.AlertaMerma WHERE AlertaID>@Alerta)<>0
        THROW 53023,'La prueba de inventario no coincide con el resultado esperado.',1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT StockActual AS StockRestaurado,@@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.Producto WHERE ProductoID=101;
-- Captura 12: stock 35, una auditoría, 0 alertas; saldo restaurado a 20.
/* FIN 12 */
GO

/* INICIO 13 | Prueba 2: salida de inventario */
USE Pagos;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DECLARE @ID BIGINT,@Aud BIGINT=(SELECT ISNULL(MAX(AuditoriaID),0) FROM dbo.AuditoriaStock),
        @Alerta BIGINT=(SELECT ISNULL(MAX(AlertaID),0) FROM dbo.AlertaMerma);
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_RegistrarAjuste 101,-8,'Salida de resistencias',@ID OUTPUT;
    SELECT @ID AS AjusteGenerado;
    SELECT *,dbo.ufn_StockBajoMinimo(StockActual,StockMinimo) AS BajoMinimo
    FROM dbo.Producto WHERE ProductoID=101;
    SELECT * FROM dbo.AuditoriaStock WHERE AuditoriaID>@Aud;
    SELECT * FROM dbo.AlertaMerma WHERE AlertaID>@Alerta;
    IF (SELECT StockActual FROM dbo.Producto WHERE ProductoID=101)<>12
       OR (SELECT COUNT(*) FROM dbo.AuditoriaStock WHERE AuditoriaID>@Aud)<>1
       OR (SELECT COUNT(*) FROM dbo.AlertaMerma WHERE AlertaID>@Alerta)<>0
        THROW 53023,'La prueba de inventario no coincide con el resultado esperado.',1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT StockActual AS StockRestaurado,@@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.Producto WHERE ProductoID=101;
-- Captura 13: stock 12, una auditoría, 0 alertas; saldo restaurado a 20.
/* FIN 13 */
GO

/* INICIO 14 | Prueba 3: cruce del stock mínimo */
USE Pagos;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DECLARE @ID BIGINT,@Aud BIGINT=(SELECT ISNULL(MAX(AuditoriaID),0) FROM dbo.AuditoriaStock),
        @Alerta BIGINT=(SELECT ISNULL(MAX(AlertaID),0) FROM dbo.AlertaMerma);
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_RegistrarAjuste 101,-15,'Salida bajo el mínimo',@ID OUTPUT;
    SELECT @ID AS AjusteGenerado;
    SELECT *,dbo.ufn_StockBajoMinimo(StockActual,StockMinimo) AS BajoMinimo
    FROM dbo.Producto WHERE ProductoID=101;
    SELECT * FROM dbo.AuditoriaStock WHERE AuditoriaID>@Aud;
    SELECT * FROM dbo.AlertaMerma WHERE AlertaID>@Alerta;
    IF (SELECT StockActual FROM dbo.Producto WHERE ProductoID=101)<>5
       OR (SELECT COUNT(*) FROM dbo.AuditoriaStock WHERE AuditoriaID>@Aud)<>1
       OR (SELECT COUNT(*) FROM dbo.AlertaMerma WHERE AlertaID>@Alerta)<>1
        THROW 53023,'La prueba de inventario no coincide con el resultado esperado.',1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT StockActual AS StockRestaurado,@@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.Producto WHERE ProductoID=101;
-- Captura 14: stock 5, una auditoría, 1 alertas; saldo restaurado a 20.
/* FIN 14 */
GO

/* INICIO 15 | Prueba 4: cuatro movimientos para tres productos */
USE Pagos;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DECLARE @Aud BIGINT=(SELECT ISNULL(MAX(AuditoriaID),0) FROM dbo.AuditoriaStock),
        @Ajuste BIGINT=(SELECT ISNULL(MAX(AjusteID),0) FROM dbo.AjusteInventario),
        @Alerta BIGINT=(SELECT ISNULL(MAX(AlertaID),0) FROM dbo.AlertaMerma);
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT dbo.AjusteInventario(ProductoID,Cantidad,Motivo)
    VALUES(101,10,'Lote multifila'),(101,-3,'Lote multifila'),
          (102,-5,'Lote multifila'),(103,4,'Lote multifila');
    SELECT * FROM dbo.Producto WHERE ProductoID IN(101,102,103) ORDER BY ProductoID;
    SELECT * FROM dbo.AjusteInventario WHERE AjusteID>@Ajuste ORDER BY AjusteID;
    SELECT * FROM dbo.AuditoriaStock WHERE AuditoriaID>@Aud ORDER BY ProductoID;
    SELECT COUNT(*) AS AlertasDelLote FROM dbo.AlertaMerma WHERE AlertaID>@Alerta;
    IF (SELECT StockActual FROM dbo.Producto WHERE ProductoID=101)<>27
     OR (SELECT StockActual FROM dbo.Producto WHERE ProductoID=102)<>25
     OR (SELECT StockActual FROM dbo.Producto WHERE ProductoID=103)<>16
     OR (SELECT COUNT(*) FROM dbo.AuditoriaStock WHERE AuditoriaID>@Aud)<>3
     OR (SELECT COUNT(*) FROM dbo.AjusteInventario WHERE AjusteID>@Ajuste)<>4
     OR EXISTS(SELECT 1 FROM dbo.AlertaMerma WHERE AlertaID>@Alerta)
        THROW 53024,'El lote multifila no fue consolidado correctamente.',1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT ProductoID,StockActual AS StockRestaurado FROM dbo.Producto ORDER BY ProductoID;
-- Captura 15: 4 ajustes, 3 productos, 3 auditorías; saldos 27,25,16 antes de revertir.
/* FIN 15 */
GO

/* INICIO 16 | Prueba 5: error y ausencia de cambios parciales */
USE Pagos;
GO
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
DECLARE @Ajustes BIGINT=(SELECT COUNT_BIG(*) FROM dbo.AjusteInventario),
        @Aud BIGINT=(SELECT COUNT_BIG(*) FROM dbo.AuditoriaStock),
        @Alertas BIGINT=(SELECT COUNT_BIG(*) FROM dbo.AlertaMerma),
        @ID BIGINT,@Capturado BIT=0;
BEGIN TRY
    EXEC dbo.usp_RegistrarAjuste 101,-999,'Prueba de salida excesiva',@ID OUTPUT;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>53021 THROW;
    SET @Capturado=1;
    SELECT ERROR_NUMBER() AS ErrorEsperado,ERROR_MESSAGE() AS Mensaje;
END CATCH;
IF @Capturado=0 THROW 53025,'No se rechazó la salida excesiva.',1;
SELECT ProductoID,StockActual FROM dbo.Producto WHERE ProductoID=101;
SELECT (SELECT COUNT_BIG(*) FROM dbo.AjusteInventario)-@Ajustes AS AjustesPersistentes,
       (SELECT COUNT_BIG(*) FROM dbo.AuditoriaStock)-@Aud AS AuditoriasPersistentes,
       (SELECT COUNT_BIG(*) FROM dbo.AlertaMerma)-@Alertas AS AlertasPersistentes,
       @@TRANCOUNT AS TransaccionesAbiertas;

-- Un lote con una fila válida y otra inválida también debe revertirse completo.
SET @Capturado=0;
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT dbo.AjusteInventario(ProductoID,Cantidad,Motivo)
    VALUES(101,1,'Parte válida del lote'),(102,-999,'Parte inválida del lote');
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>53021 THROW;
    SET @Capturado=1;
    SELECT ERROR_NUMBER() AS ErrorDelLote,ERROR_MESSAGE() AS Mensaje;
END CATCH;
IF @Capturado=0 THROW 53026,'No se rechazó el lote inválido.',1;
IF (SELECT StockActual FROM dbo.Producto WHERE ProductoID=101)<>20
 OR (SELECT StockActual FROM dbo.Producto WHERE ProductoID=102)<>30
 OR (SELECT COUNT_BIG(*) FROM dbo.AjusteInventario)<>@Ajustes
 OR (SELECT COUNT_BIG(*) FROM dbo.AuditoriaStock)<>@Aud
 OR (SELECT COUNT_BIG(*) FROM dbo.AlertaMerma)<>@Alertas
    THROW 53027,'Quedaron cambios parciales del ajuste inválido.',1;
SELECT ProductoID,StockActual FROM dbo.Producto ORDER BY ProductoID;
SELECT (SELECT COUNT_BIG(*) FROM dbo.AjusteInventario)-@Ajustes AS AjustesPersistentes,
       (SELECT COUNT_BIG(*) FROM dbo.AuditoriaStock)-@Aud AS AuditoriasPersistentes,
       (SELECT COUNT_BIG(*) FROM dbo.AlertaMerma)-@Alertas AS AlertasPersistentes,
       @@TRANCOUNT AS TransaccionesAbiertas;
-- Captura 16: error 53021; los tres conteos de cambios persistentes y transacciones = 0.
/* FIN 16 */
GO

/* INICIO 17 | Comprobación final y conservación de los pagos */
USE Pagos;
GO
IF OBJECT_ID(N'tempdb..#ControlPagos') IS NULL
    THROW 53028,'Ejecute el apartado 00 en esta misma ventana antes de la comprobación final.',1;
IF EXISTS
(
    SELECT Filas,Total FROM #ControlPagos
    EXCEPT
    SELECT COUNT_BIG(*),SUM(CONVERT(DECIMAL(38,4),IMPORTEPAGO)) FROM dbo.PAGOS
)
    THROW 53029,'Los pagos no coinciden con el control inicial.',1;
IF @@TRANCOUNT<>0 THROW 53002,'Hay una transacción abierta.',1;
SELECT a.Filas AS PagosAntes,b.Filas AS PagosDespues,a.Total AS ImporteAntes,
       b.Total AS ImporteDespues,'SIN CAMBIOS' AS Resultado
FROM #ControlPagos a CROSS JOIN
     (SELECT COUNT_BIG(*) AS Filas,SUM(CONVERT(DECIMAL(38,4),IMPORTEPAGO)) AS Total FROM dbo.PAGOS) b;
SELECT * FROM dbo.clientes ORDER BY id_cliente;
SELECT * FROM dbo.pedidos ORDER BY id_pedido;
SELECT ProductoID,StockActual,StockMinimo FROM dbo.Producto ORDER BY ProductoID;
SELECT t.name AS NombreTrigger,OBJECT_NAME(t.parent_id) AS TablaAsociada,
       e.type_desc AS Evento,t.is_disabled AS Deshabilitado
FROM sys.triggers t LEFT JOIN sys.trigger_events e ON e.object_id=t.object_id
WHERE t.parent_id IN(OBJECT_ID(N'dbo.clientes'),OBJECT_ID(N'dbo.pedidos'),OBJECT_ID(N'dbo.AjusteInventario'))
ORDER BY TablaAsociada,t.name,Evento;
SELECT name,type_desc FROM sys.objects WHERE schema_id=SCHEMA_ID(N'dbo')
 AND name IN(N'ufn_StockBajoMinimo',N'usp_RegistrarAjuste',N'vw_ClientesPedidos');
SELECT DB_NAME() AS BaseActiva,@@TRANCOUNT AS TransaccionesAbiertas;
-- Captura 17: pagos sin cambios, stocks 20/30/12 y cinco triggers propios activos.
/* FIN 17 */
GO
