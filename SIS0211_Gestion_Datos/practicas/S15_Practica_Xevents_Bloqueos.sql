-- Preparación de la práctica

-- Ventana C
USE master;
GO
CREATE DATABASE LAB_BLOQUEOS;
GO
USE LAB_BLOQUEOS;
GO

CREATE TABLE dbo.CLIENTES (
    ID INT PRIMARY KEY,
    NOMBRE VARCHAR(100) NOT NULL,
    SALDO DECIMAL(12,2) NOT NULL
);

INSERT INTO dbo.CLIENTES VALUES
    (1, 'Cliente A', 1000),
    (2, 'Cliente B', 2000),
    (3, 'Cliente C', 3000);

-- Ventanas A y B
USE LAB_BLOQUEOS;
SET IMPLICIT_TRANSACTIONS OFF;
SET LOCK_TIMEOUT -1;
SELECT @@SPID AS SESION, @@TRANCOUNT AS TransaccionesAbiertas;

-- Ventana C
SELECT name, value_in_use
FROM sys.configurations
WHERE name IN ('show advanced options', 'blocked process threshold (s)');

EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
EXEC sp_configure 'blocked process threshold (s)', 10;
RECONFIGURE;
GO

CREATE EVENT SESSION [LAB_MONITOR_BLOQUEOS] ON SERVER
ADD EVENT sqlserver.blocked_process_report,
ADD EVENT sqlserver.xml_deadlock_report,
ADD EVENT sqlserver.lock_timeout_greater_than_0
ADD TARGET package0.event_file (
    SET filename = N'LAB_MONITOR_BLOQUEOS.xel',
        max_file_size = 20,
        max_rollover_files = 3
)
WITH (MAX_DISPATCH_LATENCY = 5 SECONDS, STARTUP_STATE = OFF);
GO

ALTER EVENT SESSION [LAB_MONITOR_BLOQUEOS] ON SERVER STATE = START;

SELECT name
FROM sys.dm_xe_sessions
WHERE name = 'LAB_MONITOR_BLOQUEOS';

-- 1. Actualizar el mismo registro desde dos conexiones

-- Ventana A
USE LAB_BLOQUEOS;
BEGIN TRAN;
UPDATE dbo.CLIENTES SET SALDO = 1500 WHERE ID = 1;

-- Ventana B
USE LAB_BLOQUEOS;
SET LOCK_TIMEOUT -1;
BEGIN TRAN;
UPDATE dbo.CLIENTES SET SALDO = 1800 WHERE ID = 1;

-- Ventana C · Mientras B espera
SELECT r.session_id AS SESION_BLOQUEADA,
       r.blocking_session_id AS BLOQUEADORA,
       r.wait_type AS TIPO_ESPERA,
       r.wait_time / 1000.0 AS SEGUNDOS_ESPERA,
       r.wait_resource AS RECURSO,
       t.text AS CONSULTA
FROM sys.dm_exec_requests AS r
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) AS t
WHERE r.blocking_session_id > 0
  AND r.database_id = DB_ID('LAB_BLOQUEOS');

-- Ventanas A y después B, cuando termine el UPDATE
IF @@TRANCOUNT > 0 ROLLBACK;

-- 2. Actualizar un cliente e insertar otro desde dos conexiones

-- Ventana A
USE LAB_BLOQUEOS;
BEGIN TRAN;
UPDATE dbo.CLIENTES WITH (ROWLOCK) SET SALDO = 1500 WHERE ID = 1;

-- Ventana B
USE LAB_BLOQUEOS;
SET LOCK_TIMEOUT -1;
BEGIN TRAN;
INSERT INTO dbo.CLIENTES (ID, NOMBRE, SALDO)
VALUES (4, 'Cliente D', 4000);

-- Ventanas B y después A
IF @@TRANCOUNT > 0 ROLLBACK;

-- 3. Bloquear toda la tabla e intentar insertar un cliente

-- Ventana A
USE LAB_BLOQUEOS;
BEGIN TRAN;
UPDATE dbo.CLIENTES WITH (TABLOCKX) SET SALDO = 1500 WHERE ID = 1;

-- Ventana B
USE LAB_BLOQUEOS;
SET LOCK_TIMEOUT -1;
BEGIN TRAN;
INSERT INTO dbo.CLIENTES (ID, NOMBRE, SALDO)
VALUES (5, 'Cliente E', 5000);

-- Ventana C · Mientras B espera
SELECT r.session_id AS SESION_BLOQUEADA,
       r.blocking_session_id AS BLOQUEADORA,
       r.wait_type AS TIPO_ESPERA,
       r.wait_time / 1000.0 AS SEGUNDOS_ESPERA,
       r.wait_resource AS RECURSO,
       t.text AS CONSULTA
FROM sys.dm_exec_requests AS r
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) AS t
WHERE r.blocking_session_id > 0
  AND r.database_id = DB_ID('LAB_BLOQUEOS');

-- Ventanas A y después B, cuando termine el INSERT
IF @@TRANCOUNT > 0 ROLLBACK;

-- 4. Actualizar un cliente e intentar consultarlo desde otra conexión

-- Ventana A
USE LAB_BLOQUEOS;
BEGIN TRAN;
UPDATE dbo.CLIENTES SET SALDO = 1500 WHERE ID = 1;

-- Ventana B
USE LAB_BLOQUEOS;
SET LOCK_TIMEOUT -1;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
BEGIN TRAN;
SELECT * FROM dbo.CLIENTES WITH (READCOMMITTEDLOCK) WHERE ID = 1;

-- Ventana C · Mientras B espera
SELECT r.session_id AS SESION_BLOQUEADA,
       r.blocking_session_id AS BLOQUEADORA,
       r.wait_type AS TIPO_ESPERA,
       r.wait_time / 1000.0 AS SEGUNDOS_ESPERA,
       r.wait_resource AS RECURSO,
       t.text AS CONSULTA
FROM sys.dm_exec_requests AS r
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) AS t
WHERE r.blocking_session_id > 0
  AND r.database_id = DB_ID('LAB_BLOQUEOS');

-- Ventanas A y después B, cuando termine el SELECT
IF @@TRANCOUNT > 0 ROLLBACK;

-- 5. Limitar el tiempo de espera de una inserción

-- Ventana A
USE LAB_BLOQUEOS;
BEGIN TRAN;
UPDATE dbo.CLIENTES WITH (TABLOCKX) SET SALDO = 1500 WHERE ID = 1;

-- Ventana B
USE LAB_BLOQUEOS;
SET LOCK_TIMEOUT 5000;
INSERT INTO dbo.CLIENTES (ID, NOMBRE, SALDO)
VALUES (6, 'Cliente F', 6000);

-- Ventana A · Después del error 1222
IF @@TRANCOUNT > 0 ROLLBACK;

-- Ventana B
SET LOCK_TIMEOUT -1;

-- 6. Provocar un interbloqueo entre dos transacciones

-- Ventana A · Paso 1
USE LAB_BLOQUEOS;
SET DEADLOCK_PRIORITY NORMAL;
BEGIN TRAN;
UPDATE dbo.CLIENTES SET SALDO = 1100 WHERE ID = 1;

-- Ventana B · Paso 2
USE LAB_BLOQUEOS;
SET LOCK_TIMEOUT -1;
SET DEADLOCK_PRIORITY LOW;
BEGIN TRAN;
UPDATE dbo.CLIENTES SET SALDO = 2200 WHERE ID = 2;

-- Ventana A · Paso 3
UPDATE dbo.CLIENTES SET SALDO = 1200 WHERE ID = 2;

-- Ventana B · Paso 4, mientras A espera
UPDATE dbo.CLIENTES SET SALDO = 2100 WHERE ID = 1;

-- Ventanas A y B · Después del error 1205
IF @@TRANCOUNT > 0 ROLLBACK;
SET DEADLOCK_PRIORITY NORMAL;
SELECT @@TRANCOUNT AS TRANSACCIONES_ABIERTAS;

-- 7. Verificar los datos al finalizar las pruebas

-- Ventanas A y B
IF @@TRANCOUNT > 0 ROLLBACK;
SET DEADLOCK_PRIORITY NORMAL;
SELECT @@TRANCOUNT AS TRANSACCIONES_ABIERTAS;

-- Ventana C
SELECT ID, NOMBRE, SALDO
FROM LAB_BLOQUEOS.dbo.CLIENTES
ORDER BY ID;

-- 8. Detener y eliminar la sesión de monitoreo

-- Ventana C · Después de guardar las evidencias
ALTER EVENT SESSION [LAB_MONITOR_BLOQUEOS] ON SERVER STATE = STOP;
DROP EVENT SESSION [LAB_MONITOR_BLOQUEOS] ON SERVER;

SELECT name AS SESION_DE_EVENTOS
FROM sys.server_event_sessions
WHERE name = 'LAB_MONITOR_BLOQUEOS';

-- 9. Restaurar la configuración del servidor

-- Ventana C
EXEC sp_configure 'blocked process threshold (s)', 0;
RECONFIGURE;
EXEC sp_configure 'show advanced options', 0;
RECONFIGURE;

SELECT name AS OPCION, value_in_use AS VALOR_ACTIVO
FROM sys.configurations
WHERE name IN ('blocked process threshold (s)', 'show advanced options');

-- 10. Eliminar la base de datos de la práctica

-- Ventanas A y B
USE master;

-- Ventana C
USE master;
GO
DROP DATABASE LAB_BLOQUEOS;
GO
SELECT name AS BASE_DE_DATOS
FROM sys.databases
WHERE name = 'LAB_BLOQUEOS';
