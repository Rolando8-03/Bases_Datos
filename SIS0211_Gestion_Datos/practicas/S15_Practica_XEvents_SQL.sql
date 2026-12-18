CREATE EVENT SESSION [UAM_Consultas_Lentas] ON SERVER
ADD EVENT sqlserver.sql_batch_completed(
    ACTION(sqlserver.sql_text, sqlserver.session_id)
    WHERE ([duration] > (1000000)))
ADD TARGET package0.event_file(
    SET filename = N'C:\XE\UAM_Consultas_Lentas.xel', max_file_size = (20));
GO

ALTER EVENT SESSION [UAM_Consultas_Lentas] ON SERVER STATE = START;
GO

WAITFOR DELAY '00:00:02';
GO

SELECT
    x.event_data.value('(event/@name)[1]', 'sysname') AS Evento,
    x.event_data.value('(event/data[@name="duration"]/value)[1]', 'bigint') / 1000.0 AS Duracion_ms,
    x.event_data.value('(event/action[@name="sql_text"]/value)[1]', 'nvarchar(max)') AS TextoSQL
FROM sys.fn_xe_file_target_read_file('C:\XE\UAM_Consultas_Lentas*.xel', NULL, NULL, NULL) AS f
CROSS APPLY (SELECT CAST(f.event_data AS xml) AS event_data) AS x;
GO

USE BD_REGION_1;
GO

IF OBJECT_ID('dbo.CUENTAS_CONCURRENCIA', 'U') IS NOT NULL
    DROP TABLE dbo.CUENTAS_CONCURRENCIA;
GO

CREATE TABLE dbo.CUENTAS_CONCURRENCIA (
    CuentaID INT PRIMARY KEY,
    Titular VARCHAR(50) NOT NULL,
    Saldo DECIMAL(18,2) NOT NULL
);

INSERT INTO dbo.CUENTAS_CONCURRENCIA VALUES
    (1, 'Juan Pérez', 1000.00),
    (2, 'María López', 2500.00);
GO

SELECT * FROM dbo.CUENTAS_CONCURRENCIA;
GO

USE BD_REGION_1;
GO

SELECT @@SPID AS SPID_Bloqueador;
BEGIN TRANSACTION;

UPDATE dbo.CUENTAS_CONCURRENCIA
SET Saldo = Saldo + 500
WHERE CuentaID = 1;
GO

USE BD_REGION_1;
GO

SELECT @@SPID AS SPID_Bloqueado;

UPDATE dbo.CUENTAS_CONCURRENCIA
SET Saldo = Saldo - 200
WHERE CuentaID = 1;
GO

SELECT r.session_id AS SPID_Bloqueado,
       r.blocking_session_id AS SPID_Bloqueador,
       s.host_name AS Equipo,
       r.wait_type,
       r.wait_time / 1000.0 AS Espera_segundos,
       t.text AS Consulta_Bloqueada
FROM sys.dm_exec_requests AS r
JOIN sys.dm_exec_sessions AS s ON r.session_id = s.session_id
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) AS t
WHERE r.blocking_session_id <> 0;
GO

SELECT session_id,
       wait_type,
       wait_duration_ms / 1000.0 AS Espera_segundos,
       blocking_session_id
FROM sys.dm_os_waiting_tasks
WHERE blocking_session_id IS NOT NULL;
GO

USE BD_REGION_1;
SELECT * FROM dbo.CUENTAS_CONCURRENCIA;
