/*
Administración y Gestión de Bases de Datos
Auditoría de clientes e instrumentos
Rolando Enrique Mayorga Mena

Abrir el archivo en SSMS y ejecutar los apartados 00 a 07 en orden.
Se utiliza la base TiendaMusical, creada en el primer apartado.
Seleccionar cada apartado completo, incluidos sus GO y ROLLBACK.
Las tablas y los datos iniciales se conservan; los cambios de prueba se revierten.
Los saltos en las columnas IDENTITY después de un ROLLBACK son normales.
*/

/* INICIO 00 | Base de datos y clientes */
USE master;
GO
IF DB_ID(N'TiendaMusical') IS NULL
    EXEC(N'CREATE DATABASE TiendaMusical;');
GO
USE TiendaMusical;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF OBJECT_ID(N'dbo.Clientes',N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Clientes
    (id_cliente INT PRIMARY KEY, nombre_cliente VARCHAR(100) NOT NULL,
     direccion VARCHAR(200) NULL, telefono VARCHAR(20) NULL);
END;
IF COL_LENGTH(N'dbo.Clientes',N'nombre_cliente') IS NULL
    THROW 52000,'La tabla Clientes existente no tiene la estructura de esta práctica.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.Clientes WHERE id_cliente=1)
    INSERT dbo.Clientes VALUES(1,'Juan Perez','Colonia Centro, Managua','8888-1111');
IF NOT EXISTS(SELECT 1 FROM dbo.Clientes WHERE id_cliente=2)
    INSERT dbo.Clientes VALUES(2,'Maria Lopez','Lomas de Monserrat','8888-2222');
SELECT DB_NAME() AS BaseActiva;
SELECT * FROM dbo.Clientes ORDER BY id_cliente;
-- Captura 00: base independiente y clientes iniciales.
/* FIN 00 */
GO

/* INICIO 01 | Auditoría de inserciones de clientes */
USE TiendaMusical;
GO
IF OBJECT_ID(N'dbo.Auditoria_Clientes',N'U') IS NULL
    CREATE TABLE dbo.Auditoria_Clientes
    (id_auditoria INT IDENTITY PRIMARY KEY, accion VARCHAR(20),
     nombre_cliente VARCHAR(100), fecha DATETIME DEFAULT GETDATE());
GO
CREATE OR ALTER TRIGGER dbo.trg_auditoria_clientes
ON dbo.Clientes AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.Auditoria_Clientes(accion,nombre_cliente)
    SELECT 'INSERT',nombre_cliente FROM inserted;
END;
GO
IF @@TRANCOUNT<>0 THROW 52001,'Hay una transacción abierta.',1;
IF EXISTS(SELECT 1 FROM dbo.Clientes WHERE id_cliente=7)
    THROW 52002,'El cliente de prueba 7 ya existe.',1;
DECLARE @Antes INT=(SELECT ISNULL(MAX(id_auditoria),0) FROM dbo.Auditoria_Clientes);
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT dbo.Clientes VALUES(7,'Cliente X','Bello Horizonte','77778888');
    SELECT * FROM dbo.Clientes WHERE id_cliente=7;
    SELECT * FROM dbo.Auditoria_Clientes WHERE id_auditoria>@Antes;
    DELETE dbo.Clientes WHERE id_cliente=7;
    SELECT COUNT(*) AS FilasAuditadasTrasInsertarYEliminar
    FROM dbo.Auditoria_Clientes WHERE id_auditoria>@Antes;
    IF (SELECT COUNT(*) FROM dbo.Auditoria_Clientes WHERE id_auditoria>@Antes)<>1
        THROW 52003,'Se esperaba un registro de INSERT y ninguno de DELETE.',1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT COUNT(*) AS ClientePruebaRestante FROM dbo.Clientes WHERE id_cliente=7;
-- Captura 01: se audita INSERT; el trigger no está definido para DELETE.
/* FIN 01 */
GO

/* INICIO 02 | Marcas e instrumentos y auditoría de INSERT */
USE TiendaMusical;
GO
IF OBJECT_ID(N'dbo.Marcas',N'U') IS NULL
    CREATE TABLE dbo.Marcas(id_marca INT PRIMARY KEY,nombre_marca VARCHAR(50) NOT NULL);
IF OBJECT_ID(N'dbo.Instrumentos',N'U') IS NULL
    CREATE TABLE dbo.Instrumentos
    (id_instrumento INT PRIMARY KEY,nombre VARCHAR(100),id_marca INT NULL,
     precio DECIMAL(10,2) NOT NULL,
     CONSTRAINT FK_Marca FOREIGN KEY(id_marca) REFERENCES dbo.Marcas(id_marca));
IF OBJECT_ID(N'dbo.Auditoria_Instrumentos',N'U') IS NULL
    CREATE TABLE dbo.Auditoria_Instrumentos
    (id_instrumento INT IDENTITY PRIMARY KEY,accion VARCHAR(20),nombre VARCHAR(100),
     fecha DATETIME DEFAULT GETDATE());
-- Esta identidad identifica el registro de auditoría. Puede diferir
-- del id_instrumento de la tabla Instrumentos.
IF NOT EXISTS(SELECT 1 FROM dbo.Marcas WHERE id_marca=1) INSERT dbo.Marcas VALUES(1,'Yamaha');
IF NOT EXISTS(SELECT 1 FROM dbo.Marcas WHERE id_marca=2) INSERT dbo.Marcas VALUES(2,'Fender');
IF NOT EXISTS(SELECT 1 FROM dbo.Marcas WHERE id_marca=3) INSERT dbo.Marcas VALUES(3,'Roland');
GO
CREATE OR ALTER TRIGGER dbo.trg_auditoria_instrumentos
ON dbo.Instrumentos AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.Auditoria_Instrumentos(accion,nombre)
    SELECT 'INSERT',nombre FROM inserted;
END;
GO
IF NOT EXISTS(SELECT 1 FROM dbo.Instrumentos WHERE id_instrumento=3)
    INSERT dbo.Instrumentos VALUES(3,'Arpa',2,450.00);
SELECT * FROM dbo.Marcas ORDER BY id_marca;
SELECT * FROM dbo.Instrumentos ORDER BY id_instrumento;
SELECT * FROM dbo.Auditoria_Instrumentos ORDER BY id_instrumento;
-- Captura 02: Arpa, marca Fender e importe 450; auditoría de su inserción.
/* FIN 02 */
GO

/* INICIO 03 | Auditoría de cambios en instrumentos */
USE TiendaMusical;
GO
IF OBJECT_ID(N'dbo.Auditoria_Update_Instrumentos',N'U') IS NULL
    CREATE TABLE dbo.Auditoria_Update_Instrumentos
    (id_auditoria INT IDENTITY PRIMARY KEY,nombre_anterior VARCHAR(100),
     nombre_nuevo VARCHAR(100),precio_anterior DECIMAL(10,2),precio_nuevo DECIMAL(10,2),
     fecha DATETIME DEFAULT GETDATE());
GO
CREATE OR ALTER TRIGGER dbo.trg_update_instrumentos
ON dbo.Instrumentos AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.Auditoria_Update_Instrumentos
          (nombre_anterior,nombre_nuevo,precio_anterior,precio_nuevo)
    SELECT d.nombre,i.nombre,d.precio,i.precio
    FROM deleted d JOIN inserted i ON i.id_instrumento=d.id_instrumento;
END;
GO
IF @@TRANCOUNT<>0 THROW 52001,'Hay una transacción abierta.',1;
DECLARE @Antes INT=(SELECT ISNULL(MAX(id_auditoria),0) FROM dbo.Auditoria_Update_Instrumentos);
BEGIN TRY
    BEGIN TRANSACTION;
    SELECT * FROM dbo.Instrumentos WHERE id_instrumento=3;
    UPDATE dbo.Instrumentos SET precio=550 WHERE id_instrumento=3;
    SELECT * FROM dbo.Auditoria_Update_Instrumentos WHERE id_auditoria>@Antes;
    SELECT * FROM dbo.Instrumentos WHERE id_instrumento=3;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT precio AS PrecioRestaurado FROM dbo.Instrumentos WHERE id_instrumento=3;
-- Captura 03: precio anterior y nuevo; 450 se restaura al terminar.
/* FIN 03 */
GO

/* INICIO 04 | Control de reducción de precios y reversión */
USE TiendaMusical;
GO
CREATE OR ALTER TRIGGER dbo.trg_control_precio
ON dbo.Instrumentos AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS(SELECT 1 FROM inserted i JOIN deleted d
              ON i.id_instrumento=d.id_instrumento WHERE i.precio<d.precio*0.5)
        THROW 52010,'No se puede reducir el precio más del 50 por ciento.',1;
END;
GO
IF @@TRANCOUNT<>0 THROW 52001,'Hay una transacción abierta.',1;
DECLARE @Precio DECIMAL(10,2)=(SELECT precio FROM dbo.Instrumentos WHERE id_instrumento=3),
        @Auditorias INT=(SELECT COUNT(*) FROM dbo.Auditoria_Update_Instrumentos),
        @Capturado BIT=0;
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.Instrumentos SET precio=precio*0.4 WHERE id_instrumento=3;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER()<>52010 THROW;
    SET @Capturado=1;
    SELECT ERROR_NUMBER() AS ErrorEsperado,ERROR_MESSAGE() AS Mensaje;
END CATCH;
IF @Capturado=0 THROW 52011,'No se rechazó la reducción del 60 por ciento.',1;
SELECT @Precio AS PrecioAntes,precio AS PrecioDespues,
       (SELECT COUNT(*) FROM dbo.Auditoria_Update_Instrumentos)-@Auditorias AS AuditoriasPersistentes,
       @@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.Instrumentos WHERE id_instrumento=3;
IF (SELECT precio FROM dbo.Instrumentos WHERE id_instrumento=3)<>@Precio
 OR (SELECT COUNT(*) FROM dbo.Auditoria_Update_Instrumentos)<>@Auditorias
    THROW 52012,'La operación inválida dejó cambios parciales.',1;

-- El límite exacto de 50 por ciento sí se permite.
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.Instrumentos SET precio=precio*0.5 WHERE id_instrumento=3;
    SELECT precio AS PrecioAlLimitePermitido FROM dbo.Instrumentos WHERE id_instrumento=3;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
-- Captura 04: error controlado, mismo precio y cero auditorías persistentes;
-- con la base inicial, 180 se rechaza y 225 se permite antes del ROLLBACK.
/* FIN 04 */
GO

/* INICIO 05 | Registro de cambios de marca */
USE TiendaMusical;
GO
-- Historial de las marcas anteriores y nuevas de cada instrumento.
IF OBJECT_ID(N'dbo.Auditoria_Marca',N'U') IS NULL
    CREATE TABLE dbo.Auditoria_Marca
    (id_auditoria INT IDENTITY PRIMARY KEY,instrumento VARCHAR(100),
     marca_anterior INT NULL,marca_nueva INT NULL,fecha DATETIME DEFAULT GETDATE());
GO
CREATE OR ALTER TRIGGER dbo.trg_update_marca
ON dbo.Instrumentos AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.Auditoria_Marca(instrumento,marca_anterior,marca_nueva)
    SELECT i.nombre,d.id_marca,i.id_marca FROM inserted i
    JOIN deleted d ON i.id_instrumento=d.id_instrumento
    WHERE i.id_marca<>d.id_marca
       OR (i.id_marca IS NULL AND d.id_marca IS NOT NULL)
       OR (i.id_marca IS NOT NULL AND d.id_marca IS NULL);
END;
GO
IF @@TRANCOUNT<>0 THROW 52001,'Hay una transacción abierta.',1;
DECLARE @Antes INT=(SELECT ISNULL(MAX(id_auditoria),0) FROM dbo.Auditoria_Marca);
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.Instrumentos SET id_marca=1 WHERE id_instrumento=3;
    SELECT * FROM dbo.Auditoria_Marca WHERE id_auditoria>@Antes;
    IF (SELECT COUNT(*) FROM dbo.Auditoria_Marca WHERE id_auditoria>@Antes)<>1
        THROW 52013,'Se esperaba un cambio de marca.',1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT id_marca AS MarcaRestaurada FROM dbo.Instrumentos WHERE id_instrumento=3;
-- Captura 05: cambio 2 a 1 y restauración de la marca 2.
/* FIN 05 */
GO

/* INICIO 06 | Vista de consulta y alcance de SELECT */
USE TiendaMusical;
GO
CREATE OR ALTER VIEW dbo.vw_Instrumentos_Publico
AS
SELECT nombre,precio,SYSTEM_USER AS usuario_bd,HOST_NAME() AS equipo,
       APP_NAME() AS aplicacion,GETDATE() AS fecha_consulta
FROM dbo.Instrumentos;
GO
DECLARE @Antes INT=(SELECT COUNT(*) FROM dbo.Auditoria_Instrumentos);
SELECT * FROM dbo.vw_Instrumentos_Publico;
SELECT (SELECT COUNT(*) FROM dbo.Auditoria_Instrumentos)-@Antes AS AuditoriasGeneradasPorSelect;
-- Captura 06: datos y contexto de la consulta; SELECT no genera auditoría DML.
/* FIN 06 */
GO

/* INICIO 07 | Catálogo de triggers y comprobación final */
USE TiendaMusical;
GO
SELECT t.name AS TriggerNombre,OBJECT_NAME(t.parent_id) AS Tabla,
       e.type_desc AS Evento,t.is_disabled AS Deshabilitado,
       t.is_instead_of_trigger AS EsInsteadOf
FROM sys.triggers t LEFT JOIN sys.trigger_events e ON e.object_id=t.object_id
WHERE t.parent_class=1 AND t.is_ms_shipped=0 ORDER BY Tabla,TriggerNombre,Evento;
SELECT * FROM dbo.Clientes ORDER BY id_cliente;
SELECT * FROM dbo.Instrumentos ORDER BY id_instrumento;
SELECT DB_NAME() AS BaseActiva,@@TRANCOUNT AS TransaccionesAbiertas;
-- Captura 07: cinco triggers activos; Arpa con precio 450 y marca 2.
/* FIN 07 */
GO
