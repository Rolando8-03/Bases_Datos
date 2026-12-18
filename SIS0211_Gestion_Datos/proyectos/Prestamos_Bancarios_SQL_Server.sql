-- PRÉSTAMOS BANCARIOS EN SQL SERVER 2022
-- El archivo reúne las ocho actividades en orden.
-- En una base ya preparada, continuar desde la actividad pendiente o usar sus consultas de verificación.
-- En SSMS, seleccionar el tramo correspondiente y ejecutarlo con F5.
-- Las pruebas de las actividades 06 a 08 requieren las ventanas A, B y C en la secuencia indicada.

-- Este encabezado protege contra una ejecución accidental de todo el archivo.
PRINT N'Seleccione la actividad que necesita ejecutar. Use las ventanas indicadas para las pruebas de concurrencia.';
SET NOEXEC ON;
GO

-- 01. Carga y modelo relacional

-- 01.1 Crear la base de datos
USE master;
GO
IF DB_ID(N'BD_PRESTAMOS_BANCARIOS') IS NOT NULL
    THROW 51001, N'BD_PRESTAMOS_BANCARIOS ya existe.', 1;

EXEC(N'CREATE DATABASE BD_PRESTAMOS_BANCARIOS;');

SELECT name AS BaseDeDatos, state_desc AS Estado
FROM sys.databases
WHERE name = N'BD_PRESTAMOS_BANCARIOS';
GO

-- 01.2 Crear y cargar las tablas STG
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Los datos se leen desde C:\LAB_PRESTAMOS en el servidor.
CREATE TABLE dbo.STG_CLIENTES (
    ClienteID int, Nombre nvarchar(150), Identificacion varchar(35), Correo varchar(180)
);
CREATE TABLE dbo.STG_PRESTAMOS (
    PrestamoID int, ClienteID int, FechaPrestamo varchar(25), MontoOriginal decimal(18,2)
);
CREATE TABLE dbo.STG_PAGOS (
    PagoID int, PrestamoID int, FechaPago varchar(25), MontoPago decimal(18,2), FormaPago varchar(30)
);

BULK INSERT dbo.STG_CLIENTES FROM 'C:\LAB_PRESTAMOS\CLIENTES.txt'
WITH (FIRSTROW = 2, FIELDTERMINATOR = '|', ROWTERMINATOR = '0x0a', MAXERRORS = 0);
BULK INSERT dbo.STG_PRESTAMOS FROM 'C:\LAB_PRESTAMOS\PRESTAMOS.txt'
WITH (FIRSTROW = 2, FIELDTERMINATOR = '|', ROWTERMINATOR = '0x0a', MAXERRORS = 0);
BULK INSERT dbo.STG_PAGOS FROM 'C:\LAB_PRESTAMOS\PAGOS.txt'
WITH (FIRSTROW = 2, FIELDTERMINATOR = '|', ROWTERMINATOR = '0x0a', MAXERRORS = 0);

SELECT 'STG_CLIENTES' AS Tabla, COUNT(*) AS Filas FROM dbo.STG_CLIENTES
UNION ALL SELECT 'STG_PRESTAMOS', COUNT(*) FROM dbo.STG_PRESTAMOS
UNION ALL SELECT 'STG_PAGOS', COUNT(*) FROM dbo.STG_PAGOS;
GO

-- 01.3 Validar los datos antes de cargarlos
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Continuar con 01.4 cuando los diez controles den 0 y los conteos sean 100, 200 y 1000.
SELECT 'Clientes con datos requeridos inválidos' AS Control, COUNT(*) AS Incidencias
FROM dbo.STG_CLIENTES
WHERE ClienteID IS NULL OR ClienteID <= 0 OR NULLIF(TRIM(Nombre), '') IS NULL
   OR NULLIF(TRIM(Identificacion), '') IS NULL OR NULLIF(TRIM(Correo), '') IS NULL
UNION ALL
SELECT 'Préstamos con datos requeridos inválidos', COUNT(*) FROM dbo.STG_PRESTAMOS
WHERE PrestamoID IS NULL OR PrestamoID <= 0 OR ClienteID IS NULL OR MontoOriginal IS NULL
   OR MontoOriginal <= 0 OR TRY_CONVERT(date, NULLIF(TRIM(FechaPrestamo), ''), 23) IS NULL
UNION ALL
SELECT 'Pagos con datos requeridos inválidos', COUNT(*) FROM dbo.STG_PAGOS
WHERE PagoID IS NULL OR PagoID <= 0 OR PrestamoID IS NULL OR MontoPago IS NULL OR MontoPago <= 0
   OR TRY_CONVERT(date, NULLIF(TRIM(FechaPago), ''), 23) IS NULL OR FormaPago IS NULL
   OR FormaPago COLLATE Latin1_General_100_BIN2 NOT IN ('TARJETA', 'DEBITO_AUTO', 'SUCURSAL', 'TRANSFERENCIA')
   OR DATALENGTH(FormaPago) <> LEN(FormaPago)
UNION ALL
SELECT 'ClienteID duplicado', COUNT(*) FROM (
    SELECT ClienteID FROM dbo.STG_CLIENTES GROUP BY ClienteID HAVING COUNT(*) > 1
) AS D
UNION ALL
SELECT 'PrestamoID duplicado', COUNT(*) FROM (
    SELECT PrestamoID FROM dbo.STG_PRESTAMOS GROUP BY PrestamoID HAVING COUNT(*) > 1
) AS D
UNION ALL
SELECT 'PagoID duplicado', COUNT(*) FROM (
    SELECT PagoID FROM dbo.STG_PAGOS GROUP BY PagoID HAVING COUNT(*) > 1
) AS D
UNION ALL
SELECT 'Préstamos sin cliente', COUNT(*)
FROM dbo.STG_PRESTAMOS AS P LEFT JOIN dbo.STG_CLIENTES AS C ON C.ClienteID = P.ClienteID
WHERE C.ClienteID IS NULL
UNION ALL
SELECT 'Pagos sin préstamo', COUNT(*)
FROM dbo.STG_PAGOS AS G LEFT JOIN dbo.STG_PRESTAMOS AS P ON P.PrestamoID = G.PrestamoID
WHERE P.PrestamoID IS NULL
UNION ALL
SELECT 'Pagos anteriores a la concesión', COUNT(*)
FROM dbo.STG_PAGOS AS G JOIN dbo.STG_PRESTAMOS AS P ON P.PrestamoID = G.PrestamoID
WHERE TRY_CONVERT(date, G.FechaPago, 23) < TRY_CONVERT(date, P.FechaPrestamo, 23)
UNION ALL
SELECT 'Préstamos con abonos superiores al capital', COUNT(*) FROM (
    SELECT P.PrestamoID
    FROM dbo.STG_PRESTAMOS AS P JOIN dbo.STG_PAGOS AS G ON G.PrestamoID = P.PrestamoID
    GROUP BY P.PrestamoID, P.MontoOriginal
    HAVING SUM(G.MontoPago) > P.MontoOriginal
) AS D;
GO

-- 01.4 Crear las tablas definitivas y cargar los datos
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE TABLE dbo.CLIENTES (
    ClienteID int PRIMARY KEY,
    Nombre nvarchar(150) NOT NULL,
    Identificacion varchar(35) NOT NULL,
    Correo varchar(180) NOT NULL
);

CREATE TABLE dbo.PRESTAMOS (
    PrestamoID int PRIMARY KEY,
    ClienteID int NOT NULL REFERENCES dbo.CLIENTES (ClienteID),
    FechaPrestamo date NOT NULL,
    MontoOriginal decimal(18,2) NOT NULL CHECK (MontoOriginal > 0),
    SaldoPendiente decimal(18,2) NOT NULL,
    Estado varchar(12) NOT NULL,
    CONSTRAINT CK_PRESTAMOS_SALDO CHECK (SaldoPendiente BETWEEN 0 AND MontoOriginal),
    CONSTRAINT CK_PRESTAMOS_ESTADO CHECK (
        (Estado = 'ACTIVO' AND SaldoPendiente > 0)
        OR (Estado = 'CANCELADO' AND SaldoPendiente = 0)
    )
);

CREATE TABLE dbo.PAGOS (
    PagoID int PRIMARY KEY,
    PrestamoID int NOT NULL REFERENCES dbo.PRESTAMOS (PrestamoID),
    FechaPago date NOT NULL,
    MontoPago decimal(18,2) NOT NULL CHECK (MontoPago > 0),
    FormaPago varchar(15) COLLATE Latin1_General_100_BIN2 NOT NULL,
    CONSTRAINT CK_PAGOS_FORMA CHECK (
        FormaPago IN ('TARJETA', 'DEBITO_AUTO', 'SUCURSAL', 'TRANSFERENCIA')
        AND DATALENGTH(FormaPago) = LEN(FormaPago)
    )
);

CREATE TABLE dbo.AUDITORIA_PRESTAMOS (
    AuditoriaID bigint IDENTITY(1,1) PRIMARY KEY,
    PrestamoID int NOT NULL REFERENCES dbo.PRESTAMOS (PrestamoID),
    SaldoAnterior decimal(18,2) NOT NULL,
    SaldoNuevo decimal(18,2) NOT NULL,
    EstadoAnterior varchar(12) NOT NULL,
    EstadoNuevo varchar(12) NOT NULL,
    Usuario sysname NOT NULL,
    Fecha datetime2(3) NOT NULL
);

INSERT INTO dbo.CLIENTES (ClienteID, Nombre, Identificacion, Correo)
SELECT ClienteID, Nombre, Identificacion, Correo FROM dbo.STG_CLIENTES;

INSERT INTO dbo.PRESTAMOS (PrestamoID, ClienteID, FechaPrestamo, MontoOriginal, SaldoPendiente, Estado)
SELECT PrestamoID, ClienteID, CONVERT(date, FechaPrestamo, 23), MontoOriginal, MontoOriginal, 'ACTIVO'
FROM dbo.STG_PRESTAMOS;

INSERT INTO dbo.PAGOS (PagoID, PrestamoID, FechaPago, MontoPago, FormaPago)
SELECT PagoID, PrestamoID, CONVERT(date, FechaPago, 23), MontoPago, FormaPago FROM dbo.STG_PAGOS;

SELECT 'CLIENTES' AS Tabla, COUNT(*) AS Filas FROM dbo.CLIENTES
UNION ALL SELECT 'PRESTAMOS', COUNT(*) FROM dbo.PRESTAMOS
UNION ALL SELECT 'PAGOS', COUNT(*) FROM dbo.PAGOS
UNION ALL SELECT 'AUDITORIA_PRESTAMOS', COUNT(*) FROM dbo.AUDITORIA_PRESTAMOS;
GO

-- 01.5 Mostrar las relaciones del modelo
USE BD_PRESTAMOS_BANCARIOS;
GO
-- En SSMS, crear el diagrama desde Diagramas de base de datos con estas cuatro tablas.
SELECT OBJECT_NAME(referenced_object_id) AS TablaPadre,
       OBJECT_NAME(parent_object_id) AS TablaHija, name AS ClaveForanea
FROM sys.foreign_keys
WHERE parent_object_id IN (OBJECT_ID('dbo.PRESTAMOS'), OBJECT_ID('dbo.PAGOS'),
                          OBJECT_ID('dbo.AUDITORIA_PRESTAMOS'))
ORDER BY TablaPadre, TablaHija;
GO

-- 02. Consultas y actualización de datos

-- 02.1 Recaudación mensual
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT DATEFROMPARTS(YEAR(FechaPago), MONTH(FechaPago), 1) AS Mes,
       COUNT(*) AS CantidadPagos, SUM(MontoPago) AS TotalRecaudado
FROM dbo.PAGOS
GROUP BY DATEFROMPARTS(YEAR(FechaPago), MONTH(FechaPago), 1)
ORDER BY Mes;
GO

-- 02.2 Detalle por cliente, préstamo y mes
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT C.ClienteID, C.Nombre, P.PrestamoID,
       DATEFROMPARTS(YEAR(G.FechaPago), MONTH(G.FechaPago), 1) AS Mes,
       COUNT(*) AS CantidadPagos, SUM(G.MontoPago) AS TotalRecaudado
FROM dbo.CLIENTES AS C
JOIN dbo.PRESTAMOS AS P ON P.ClienteID = C.ClienteID
JOIN dbo.PAGOS AS G ON G.PrestamoID = P.PrestamoID
GROUP BY C.ClienteID, C.Nombre, P.PrestamoID,
         DATEFROMPARTS(YEAR(G.FechaPago), MONTH(G.FechaPago), 1)
ORDER BY C.ClienteID, P.PrestamoID, Mes;
GO

-- 02.3 Resumen por cliente, mes y forma de pago
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE OR ALTER VIEW dbo.vw_RecaudacionClienteMes
AS
SELECT P.ClienteID,
       DATEFROMPARTS(YEAR(G.FechaPago), MONTH(G.FechaPago), 1) AS Mes,
       COUNT(*) AS CantidadPagos,
       SUM(CASE WHEN G.FormaPago = 'TARJETA' THEN G.MontoPago ELSE 0 END) AS RecaudadoTarjeta,
       SUM(CASE WHEN G.FormaPago = 'DEBITO_AUTO' THEN G.MontoPago ELSE 0 END) AS RecaudadoDebito,
       SUM(CASE WHEN G.FormaPago = 'SUCURSAL' THEN G.MontoPago ELSE 0 END) AS RecaudadoSucursal,
       SUM(CASE WHEN G.FormaPago = 'TRANSFERENCIA' THEN G.MontoPago ELSE 0 END) AS RecaudadoTransferencia,
       SUM(G.MontoPago) AS TotalRecaudado
FROM dbo.PRESTAMOS AS P
JOIN dbo.PAGOS AS G ON G.PrestamoID = P.PrestamoID
GROUP BY P.ClienteID, DATEFROMPARTS(YEAR(G.FechaPago), MONTH(G.FechaPago), 1);
GO
SELECT * FROM dbo.vw_RecaudacionClienteMes ORDER BY Mes, ClienteID;
GO

-- 02.4 Clasificación mensual de clientes
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE OR ALTER VIEW dbo.vw_ResumenClienteMes
AS
SELECT ClienteID, Mes, CantidadPagos, RecaudadoTarjeta, RecaudadoDebito,
       RecaudadoSucursal, RecaudadoTransferencia, TotalRecaudado,
       CASE WHEN TotalRecaudado >= 3000 THEN 'ALTA'
            WHEN TotalRecaudado >= 1500 THEN 'MEDIA'
            ELSE 'BAJA' END AS Clasificacion
FROM dbo.vw_RecaudacionClienteMes;
GO
SELECT * FROM dbo.vw_ResumenClienteMes ORDER BY Mes, ClienteID;
SELECT Mes, Clasificacion, COUNT(*) AS Clientes
FROM dbo.vw_ResumenClienteMes GROUP BY Mes, Clasificacion
ORDER BY Mes, Clasificacion;
GO

-- 02.5a Crear el procedimiento de conciliación histórica
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Ejecutar esta subactividad antes de crear los triggers.
CREATE OR ALTER PROCEDURE dbo.usp_ConciliarPrestamos
AS
BEGIN
    SET NOCOUNT ON;

    IF OBJECT_ID(N'dbo.tr_Prestamos_Auditoria', N'TR') IS NOT NULL
       OR OBJECT_ID(N'dbo.tr_Pagos_Aplicar', N'TR') IS NOT NULL
        THROW 51020, N'Realice la conciliación histórica antes de crear los triggers.', 1;

    UPDATE P
       SET SaldoPendiente = S.Saldo,
           Estado = CASE WHEN S.Saldo = 0 THEN 'CANCELADO' ELSE 'ACTIVO' END
    OUTPUT inserted.PrestamoID, deleted.SaldoPendiente AS SaldoAnterior,
           inserted.SaldoPendiente AS SaldoNuevo, deleted.Estado AS EstadoAnterior,
           inserted.Estado AS EstadoNuevo
    FROM dbo.PRESTAMOS AS P
    LEFT JOIN (
        SELECT PrestamoID, CONVERT(decimal(28,2), SUM(MontoPago)) AS TotalPagos
        FROM dbo.PAGOS
        GROUP BY PrestamoID
    ) AS G ON G.PrestamoID = P.PrestamoID
    CROSS APPLY (VALUES (P.MontoOriginal - COALESCE(G.TotalPagos, 0))) AS S(Saldo)
    WHERE P.SaldoPendiente <> S.Saldo
       OR P.Estado <> CASE WHEN S.Saldo = 0 THEN 'CANCELADO' ELSE 'ACTIVO' END;
END;
GO

-- 02.5b Mostrar el estado, ejecutar dos veces y comparar
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT N'Antes de conciliar' AS Momento, Estado, COUNT(*) AS Prestamos,
       SUM(SaldoPendiente) AS SaldoTotal FROM dbo.PRESTAMOS GROUP BY Estado;

EXEC dbo.usp_ConciliarPrestamos;
SELECT N'Primera ejecución' AS Momento, Estado, COUNT(*) AS Prestamos,
       SUM(SaldoPendiente) AS SaldoTotal FROM dbo.PRESTAMOS GROUP BY Estado;

EXEC dbo.usp_ConciliarPrestamos;
SELECT N'Segunda ejecución' AS Momento, Estado, COUNT(*) AS Prestamos,
       SUM(SaldoPendiente) AS SaldoTotal FROM dbo.PRESTAMOS GROUP BY Estado;

SELECT P.PrestamoID, P.MontoOriginal, P.SaldoPendiente, P.Estado
FROM dbo.PRESTAMOS AS P
WHERE NOT EXISTS (SELECT 1 FROM dbo.PAGOS AS G WHERE G.PrestamoID = P.PrestamoID)
ORDER BY P.PrestamoID;
GO

-- 02.6a Comparar los totales de recaudación
USE BD_PRESTAMOS_BANCARIOS;
GO
WITH PagosMes AS (
    SELECT DATEFROMPARTS(YEAR(FechaPago), MONTH(FechaPago), 1) AS Mes,
           COUNT(*) AS CantidadPagos, SUM(MontoPago) AS Total
    FROM dbo.PAGOS
    GROUP BY DATEFROMPARTS(YEAR(FechaPago), MONTH(FechaPago), 1)
),
ResumenMes AS (
    SELECT Mes, SUM(CantidadPagos) AS CantidadPagos, SUM(TotalRecaudado) AS Total,
           SUM(CONVERT(decimal(24,2), RecaudadoTarjeta) +
               CONVERT(decimal(24,2), RecaudadoDebito) +
               CONVERT(decimal(24,2), RecaudadoSucursal) +
               CONVERT(decimal(24,2), RecaudadoTransferencia)) AS TotalPorFormas
    FROM dbo.vw_ResumenClienteMes GROUP BY Mes
)
SELECT COALESCE(P.Mes, R.Mes) AS Mes, P.CantidadPagos AS Pagos,
       R.CantidadPagos AS PagosResumen, P.Total AS TotalPagos, R.Total AS TotalResumen,
       R.TotalPorFormas,
       CONVERT(decimal(28,2), COALESCE(P.Total, 0)) -
           CONVERT(decimal(28,2), COALESCE(R.Total, 0)) AS Diferencia,
       CASE WHEN P.Total = R.Total AND R.Total = R.TotalPorFormas
                 AND P.CantidadPagos = R.CantidadPagos
            THEN 'OK' ELSE 'REVISAR' END AS Conciliacion
FROM PagosMes AS P
FULL JOIN ResumenMes AS R ON R.Mes = P.Mes
ORDER BY Mes;

GO

-- 02.6b Verificar los saldos por préstamo
USE BD_PRESTAMOS_BANCARIOS;
GO
DROP TABLE IF EXISTS #SaldosConciliados;
WITH PagosPrestamo AS (
    SELECT PrestamoID, CONVERT(decimal(28,2), SUM(MontoPago)) AS TotalPagado
    FROM dbo.PAGOS GROUP BY PrestamoID
)
SELECT P.PrestamoID, P.MontoOriginal, COALESCE(G.TotalPagado, 0) AS TotalPagado,
       P.SaldoPendiente, P.MontoOriginal - COALESCE(G.TotalPagado, 0) AS SaldoCalculado,
       P.Estado
INTO #SaldosConciliados
FROM dbo.PRESTAMOS AS P
LEFT JOIN PagosPrestamo AS G ON G.PrestamoID = P.PrestamoID;

SELECT COUNT(*) AS PrestamosVerificados, SUM(MontoOriginal) AS CapitalOriginal,
       SUM(TotalPagado) AS TotalPagado, SUM(SaldoPendiente) AS SaldoRegistrado,
       SUM(SaldoCalculado) AS SaldoCalculado,
       COUNT(CASE WHEN SaldoPendiente <> SaldoCalculado THEN 1 END) AS Diferencias,
       COUNT(CASE WHEN SaldoPendiente < 0 OR SaldoCalculado < 0 THEN 1 END) AS SaldosNegativos,
       COUNT(CASE WHEN (SaldoCalculado = 0 AND Estado <> 'CANCELADO')
                    OR (SaldoCalculado > 0 AND Estado <> 'ACTIVO') THEN 1 END) AS EstadosIncorrectos
FROM #SaldosConciliados;

SELECT * FROM #SaldosConciliados
WHERE SaldoPendiente <> SaldoCalculado OR SaldoPendiente < 0 OR SaldoCalculado < 0
   OR (SaldoCalculado = 0 AND Estado <> 'CANCELADO')
   OR (SaldoCalculado > 0 AND Estado <> 'ACTIVO');

DROP TABLE #SaldosConciliados;
GO

-- 03. Particionamiento y carga de resúmenes

-- 03.1a Función, esquema y tabla particionada
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE PARTITION FUNCTION PF_MES (date)
AS RANGE RIGHT FOR VALUES ('20260701', '20260801', '20260901', '20261001');
GO
CREATE PARTITION SCHEME PS_MES AS PARTITION PF_MES ALL TO ([PRIMARY]);
GO
CREATE TABLE dbo.RESUMEN_CLIENTE_MES (
    Mes date NOT NULL,
    ClienteID int NOT NULL,
    CantidadPagos int NOT NULL,
    RecaudadoTarjeta decimal(24,2) NOT NULL,
    RecaudadoDebito decimal(24,2) NOT NULL,
    RecaudadoSucursal decimal(24,2) NOT NULL,
    RecaudadoTransferencia decimal(24,2) NOT NULL,
    TotalRecaudado decimal(24,2) NOT NULL,
    Clasificacion varchar(5) NOT NULL,
    CONSTRAINT PK_RESUMEN_CLIENTE_MES PRIMARY KEY CLUSTERED (Mes, ClienteID)
        ON PS_MES(Mes),
    CONSTRAINT FK_RESUMEN_CLIENTES FOREIGN KEY (ClienteID) REFERENCES dbo.CLIENTES (ClienteID),
    CONSTRAINT CK_RESUMEN_MES CHECK (DAY(Mes) = 1),
    CONSTRAINT CK_RESUMEN_CANTIDAD CHECK (CantidadPagos > 0),
    CONSTRAINT CK_RESUMEN_CLASIFICACION CHECK (Clasificacion IN ('ALTA', 'MEDIA', 'BAJA'))
) ON PS_MES(Mes);
GO

-- 03.1b Verificar función, esquema, límites y clave primaria
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT F.name AS Funcion, S.name AS Esquema,
       CONVERT(date, R.value) AS Limite,
       I.name AS ClavePrimaria, C.name AS PrimeraColumna
FROM sys.indexes AS I
JOIN sys.partition_schemes AS S ON S.data_space_id = I.data_space_id
JOIN sys.partition_functions AS F ON F.function_id = S.function_id
JOIN sys.partition_range_values AS R ON R.function_id = F.function_id
JOIN sys.index_columns AS IC ON IC.object_id = I.object_id
    AND IC.index_id = I.index_id AND IC.key_ordinal = 1
JOIN sys.columns AS C ON C.object_id = IC.object_id AND C.column_id = IC.column_id
WHERE I.object_id = OBJECT_ID(N'dbo.RESUMEN_CLIENTE_MES', N'U')
  AND I.is_primary_key = 1
ORDER BY R.boundary_id;
GO

-- 03.2 Carga inicial y conciliación
USE BD_PRESTAMOS_BANCARIOS;
GO
INSERT INTO dbo.RESUMEN_CLIENTE_MES
    (Mes, ClienteID, CantidadPagos, RecaudadoTarjeta, RecaudadoDebito, RecaudadoSucursal,
     RecaudadoTransferencia, TotalRecaudado, Clasificacion)
SELECT Mes, ClienteID, CantidadPagos, RecaudadoTarjeta, RecaudadoDebito, RecaudadoSucursal,
       RecaudadoTransferencia, TotalRecaudado, Clasificacion
FROM dbo.vw_ResumenClienteMes;

WITH Origen AS (
    SELECT DATEFROMPARTS(YEAR(FechaPago), MONTH(FechaPago), 1) AS Mes,
           COUNT(*) AS Pagos, SUM(MontoPago) AS Total
    FROM dbo.PAGOS GROUP BY DATEFROMPARTS(YEAR(FechaPago), MONTH(FechaPago), 1)
),
Destino AS (
    SELECT Mes, COUNT(*) AS Clientes, SUM(CantidadPagos) AS Pagos, SUM(TotalRecaudado) AS Total
    FROM dbo.RESUMEN_CLIENTE_MES GROUP BY Mes
)
SELECT COALESCE(O.Mes, D.Mes) AS Mes, D.Clientes, O.Pagos AS PagosOrigen,
       D.Pagos AS PagosResumen, O.Total AS TotalOrigen, D.Total AS TotalResumen,
       CASE WHEN O.Pagos = D.Pagos AND O.Total = D.Total THEN 'OK' ELSE 'REVISAR' END AS Conciliacion
FROM Origen AS O FULL JOIN Destino AS D ON D.Mes = O.Mes
ORDER BY Mes;
GO

-- 03.3 Catálogo y asignación de particiones
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT name AS Funcion, fanout AS NumeroDeParticiones, boundary_value_on_right AS LimiteALaDerecha
FROM sys.partition_functions WHERE name = N'PF_MES';

SELECT R.boundary_id AS Limite, CONVERT(date, R.value) AS FechaLimite,
       $PARTITION.PF_MES(CONVERT(date, R.value)) AS ParticionDelLimite
FROM sys.partition_range_values AS R
JOIN sys.partition_functions AS F ON F.function_id = R.function_id
WHERE F.name = N'PF_MES'
ORDER BY R.boundary_id;

SELECT I.name AS Indice, S.name AS Esquema, P.partition_number AS Particion, P.rows AS Filas
FROM sys.partitions AS P
JOIN sys.indexes AS I ON I.object_id = P.object_id AND I.index_id = P.index_id
JOIN sys.partition_schemes AS S ON S.data_space_id = I.data_space_id
WHERE P.object_id = OBJECT_ID(N'dbo.RESUMEN_CLIENTE_MES') AND P.index_id = 1
ORDER BY P.partition_number;

SELECT Mes, $PARTITION.PF_MES(Mes) AS Particion, COUNT(*) AS Filas,
       SUM(TotalRecaudado) AS Total
FROM dbo.RESUMEN_CLIENTE_MES
GROUP BY Mes, $PARTITION.PF_MES(Mes)
ORDER BY Mes;
GO

-- 03.4 Plan de ejecución real
USE BD_PRESTAMOS_BANCARIOS;
GO
-- En SSMS, activar «Incluir plan de ejecución real» (Ctrl+M) para este bloque.
-- En el plan real, abrir las propiedades (F4) del operador de RESUMEN_CLIENTE_MES.
-- Para septiembre se espera Actual Partition Count = 1 y Partitions Accessed = 4.
-- Si el panel no muestra el rango, buscar RunTimePartitionSummary en el XML del plan.
SELECT Mes, ClienteID, CantidadPagos, TotalRecaudado
FROM dbo.RESUMEN_CLIENTE_MES
WHERE Mes = CONVERT(date, '20260901', 112)
ORDER BY ClienteID;
GO

-- 03.5a Crear el procedimiento de recarga
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RecargarResumenClienteMes
    @Mes date
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Mes IS NULL OR DAY(@Mes) <> 1
        THROW 51030, N'Indique el primer día del mes que se va a recargar.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DELETE FROM dbo.RESUMEN_CLIENTE_MES WITH (UPDLOCK, HOLDLOCK)
        WHERE Mes = @Mes;

        INSERT INTO dbo.RESUMEN_CLIENTE_MES
            (Mes, ClienteID, CantidadPagos, RecaudadoTarjeta, RecaudadoDebito, RecaudadoSucursal,
             RecaudadoTransferencia, TotalRecaudado, Clasificacion)
        SELECT Mes, ClienteID, CantidadPagos, RecaudadoTarjeta, RecaudadoDebito, RecaudadoSucursal,
               RecaudadoTransferencia, TotalRecaudado, Clasificacion
        FROM dbo.vw_ResumenClienteMes
        WHERE Mes = @Mes;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- 03.5b Ejecutar dos recargas y comparar
USE BD_PRESTAMOS_BANCARIOS;
GO
DROP TABLE IF EXISTS #VerificacionRecarga;

SELECT CONVERT(nvarchar(15), N'Antes') AS Momento, COUNT(*) AS Filas,
       SUM(CantidadPagos) AS Pagos,
       SUM(TotalRecaudado) AS Total
INTO #VerificacionRecarga
FROM dbo.RESUMEN_CLIENTE_MES WHERE Mes = '20260901';

EXEC dbo.usp_RecargarResumenClienteMes @Mes = '20260901';
INSERT INTO #VerificacionRecarga
SELECT N'Recarga 1', COUNT(*), SUM(CantidadPagos), SUM(TotalRecaudado)
FROM dbo.RESUMEN_CLIENTE_MES WHERE Mes = '20260901';

EXEC dbo.usp_RecargarResumenClienteMes @Mes = '20260901';
INSERT INTO #VerificacionRecarga
SELECT N'Recarga 2', COUNT(*), SUM(CantidadPagos), SUM(TotalRecaudado)
FROM dbo.RESUMEN_CLIENTE_MES WHERE Mes = '20260901';

SELECT Momento, Filas, Pagos, Total FROM #VerificacionRecarga ORDER BY Momento;
DROP TABLE #VerificacionRecarga;
GO

-- 04. Triggers
-- Ejecutar después de 02.5, cuando los saldos ya estén conciliados.

-- 04.1 Auditoría de cambios de saldo o estado
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE OR ALTER TRIGGER dbo.tr_Prestamos_Auditoria ON dbo.PRESTAMOS
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.AUDITORIA_PRESTAMOS
        (PrestamoID, SaldoAnterior, SaldoNuevo, EstadoAnterior, EstadoNuevo, Usuario, Fecha)
    SELECT I.PrestamoID, D.SaldoPendiente, I.SaldoPendiente,
           D.Estado, I.Estado, ORIGINAL_LOGIN(), SYSDATETIME()
    FROM inserted AS I
    JOIN deleted AS D ON D.PrestamoID = I.PrestamoID
    WHERE I.SaldoPendiente <> D.SaldoPendiente OR I.Estado <> D.Estado;
END;
GO

-- 04.2a Aplicar nuevos abonos
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE OR ALTER TRIGGER dbo.tr_Pagos_Aplicar ON dbo.PAGOS
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Abonos TABLE (
        PrestamoID int PRIMARY KEY,
        MontoTotal decimal(28,2) NOT NULL,
        FechaMinima date NOT NULL
    );
    DECLARE @Prestamos int;

    INSERT INTO @Abonos (PrestamoID, MontoTotal, FechaMinima)
    SELECT PrestamoID, SUM(MontoPago), MIN(FechaPago)
    FROM inserted GROUP BY PrestamoID;
    SET @Prestamos = @@ROWCOUNT;

    -- La comprobación de saldo forma parte del mismo UPDATE que aplica el cargo.
    UPDATE P WITH (UPDLOCK)
       SET SaldoPendiente = P.SaldoPendiente - A.MontoTotal,
           Estado = CASE WHEN P.SaldoPendiente = A.MontoTotal
                         THEN 'CANCELADO' ELSE 'ACTIVO' END
    FROM dbo.PRESTAMOS AS P
    JOIN @Abonos AS A ON A.PrestamoID = P.PrestamoID
    WHERE A.MontoTotal <= P.SaldoPendiente
      AND A.FechaMinima >= P.FechaPrestamo;

    IF @@ROWCOUNT <> @Prestamos
        THROW 51041, N'Lote rechazado: existe sobrepago o un pago anterior a la concesión.', 1;
END;
GO

-- 04.2b Proteger el historial de pagos
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE OR ALTER TRIGGER dbo.tr_Pagos_SoloInsercion ON dbo.PAGOS
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted)
        THROW 51042, N'Los pagos son de solo inserción.', 1;
END;
GO

-- 04.3 Abono parcial y cancelación
USE BD_PRESTAMOS_BANCARIOS;
GO
SET XACT_ABORT ON;
BEGIN TRAN;

DECLARE @Saldo decimal(18,2) = (SELECT SaldoPendiente FROM dbo.PRESTAMOS WHERE PrestamoID = 4);

SELECT 'Antes' AS Momento, PrestamoID, SaldoPendiente, Estado
FROM dbo.PRESTAMOS WHERE PrestamoID IN (3, 4) ORDER BY PrestamoID;

INSERT INTO dbo.PAGOS (PagoID, PrestamoID, FechaPago, MontoPago, FormaPago)
VALUES (91001, 3, '20260930', 125.00, 'TARJETA'),
       (91002, 4, '20260930', @Saldo, 'TRANSFERENCIA');

SELECT PagoID, PrestamoID, MontoPago FROM dbo.PAGOS WHERE PagoID IN (91001, 91002);
SELECT 'Después de los abonos' AS Momento, PrestamoID, SaldoPendiente, Estado
FROM dbo.PRESTAMOS WHERE PrestamoID IN (3, 4) ORDER BY PrestamoID;
SELECT * FROM dbo.AUDITORIA_PRESTAMOS WHERE PrestamoID IN (3, 4) ORDER BY AuditoriaID;

IF @@TRANCOUNT > 0 ROLLBACK;
SET XACT_ABORT OFF;

SELECT 'Después de revertir' AS Momento, PrestamoID, SaldoPendiente, Estado
FROM dbo.PRESTAMOS WHERE PrestamoID IN (3, 4);
SELECT COUNT(*) AS PagosDePrueba FROM dbo.PAGOS WHERE PagoID IN (91001, 91002);
SELECT COUNT(*) AS AuditoriasDePrueba FROM dbo.AUDITORIA_PRESTAMOS WHERE PrestamoID IN (3, 4);
GO

-- 04.4a Confirmar que una fecha anterior se rechaza
USE BD_PRESTAMOS_BANCARIOS;
GO
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO dbo.PAGOS (PagoID, PrestamoID, FechaPago, MontoPago, FormaPago)
    VALUES (91003, 3, '20260101', 10.00, 'SUCURSAL');
    ROLLBACK TRANSACTION;
    THROW 51043, N'La prueba debía rechazar la fecha anterior a la concesión.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51041 THROW;
    SELECT ERROR_NUMBER() AS ErrorEsperado, ERROR_MESSAGE() AS Mensaje;
END CATCH;
GO

-- 04.4b Confirmar que UPDATE sobre pagos se rechaza
USE BD_PRESTAMOS_BANCARIOS;
GO
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.PAGOS SET FormaPago = FormaPago WHERE PagoID = 1;
    ROLLBACK TRANSACTION;
    THROW 51044, N'La prueba debía rechazar la actualización.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51042 THROW;
    SELECT N'UPDATE' AS Operacion, ERROR_NUMBER() AS ErrorEsperado, ERROR_MESSAGE() AS Mensaje;
END CATCH;
GO

-- 04.4c Confirmar que DELETE sobre pagos se rechaza
USE BD_PRESTAMOS_BANCARIOS;
GO
BEGIN TRY
    BEGIN TRANSACTION;
    DELETE dbo.PAGOS WHERE PagoID = 1;
    ROLLBACK TRANSACTION;
    THROW 51045, N'La prueba debía rechazar la eliminación.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51042 THROW;
    SELECT N'DELETE' AS Operacion, ERROR_NUMBER() AS ErrorEsperado, ERROR_MESSAGE() AS Mensaje;
END CATCH;
GO

-- 05. SQL Server Agent y Database Mail
-- Ejecutar cada bloque por separado desde la ventana C.

-- 05.1a Revisar Agent y Database Mail (ventana C)
USE master;
GO
-- En SSMS, configurar un perfil autorizado en Administración > Correo electrónico de base de datos.
-- Iniciar SQL Server Agent desde SQL Server Configuration Manager si está detenido.
-- Conservar esta misma ventana C hasta 05.6.
IF OBJECT_ID(N'tempdb..#EstadoCorreo') IS NULL
BEGIN
    SELECT name, CONVERT(int, value) AS ValorInicial, CONVERT(int, value_in_use) AS EnUsoInicial,
           CONVERT(bit, 0) AS CambioAutorizado
    INTO #EstadoCorreo
    FROM sys.configurations
    WHERE name IN ('Database Mail XPs', 'show advanced options');
END;

SELECT name, ValorInicial, EnUsoInicial FROM #EstadoCorreo;
SELECT servicename, status_desc, startup_type_desc
FROM sys.dm_server_services WHERE servicename LIKE N'SQL Server Agent (%)';
GO

-- 05.1b Habilitar Database Mail si está deshabilitado y se tiene autorización
USE master;
GO
IF EXISTS (SELECT 1 FROM #EstadoCorreo WHERE ValorInicial <> EnUsoInicial)
    THROW 51051, N'Hay cambios de configuración pendientes.', 1;

IF EXISTS (SELECT 1 FROM #EstadoCorreo WHERE name = 'Database Mail XPs' AND EnUsoInicial = 0)
BEGIN
    DECLARE @Avanzadas int = (SELECT EnUsoInicial FROM #EstadoCorreo WHERE name = 'show advanced options');
    UPDATE #EstadoCorreo SET CambioAutorizado = 1;
    EXEC sys.sp_configure 'show advanced options', 1;
    RECONFIGURE;
    EXEC sys.sp_configure 'Database Mail XPs', 1;
    RECONFIGURE;
    EXEC sys.sp_configure 'show advanced options', @Avanzadas;
    RECONFIGURE;
END;

SELECT name, value_in_use FROM sys.configurations WHERE name = 'Database Mail XPs';
GO

-- 05.1c Comprobar el perfil y la cuenta de correo
USE master;
GO
SELECT P.name AS Perfil, A.name AS Cuenta
FROM msdb.dbo.sysmail_profile AS P
JOIN msdb.dbo.sysmail_profileaccount AS PA ON PA.profile_id = P.profile_id
JOIN msdb.dbo.sysmail_account AS A ON A.account_id = PA.account_id
ORDER BY P.name, PA.sequence_number;
GO

-- 05.2 Consultar la recaudación de septiembre y la cartera por cliente
USE BD_PRESTAMOS_BANCARIOS;
GO
CREATE OR ALTER VIEW dbo.vw_ReporteCarteraCliente
AS
SELECT ClienteID, Estado, COUNT(*) AS CantidadPrestamos,
       SUM(SaldoPendiente) AS SaldoPendiente
FROM dbo.PRESTAMOS GROUP BY ClienteID, Estado;
GO

SELECT R.Mes, R.ClienteID, C.Nombre, R.CantidadPagos,
       R.RecaudadoTarjeta, R.RecaudadoDebito, R.RecaudadoSucursal,
       R.RecaudadoTransferencia, R.TotalRecaudado
FROM dbo.RESUMEN_CLIENTE_MES AS R
JOIN dbo.CLIENTES AS C ON C.ClienteID = R.ClienteID
WHERE R.Mes = '20260901'
ORDER BY R.ClienteID;

SELECT * FROM dbo.vw_ReporteCarteraCliente ORDER BY ClienteID, Estado;
GO

-- 05.3a Crear el Job de recaudación (ventana C)
USE msdb;
GO
DECLARE @Perfil sysname = N'';            -- Escribir el perfil autorizado.
DECLARE @Destinatarios varchar(4000) = '';  -- Escribir el buzón autorizado.
DECLARE @Job uniqueidentifier, @Comando nvarchar(max);
DECLARE @FechaInicial int = CONVERT(int, CONVERT(char(8), DATEADD(day, 1, GETDATE()), 112));

IF NULLIF(TRIM(@Destinatarios), '') IS NULL
   OR NOT EXISTS (SELECT 1 FROM dbo.sysmail_profile WHERE name = @Perfil)
    THROW 51052, N'Indique el perfil y el buzón de prueba autorizados.', 1;

SET @Comando = N'EXEC msdb.dbo.sp_send_dbmail
    @profile_name = N''' + REPLACE(@Perfil, N'''', N'''''') + N''',
    @recipients = ''' + REPLACE(@Destinatarios, '''', '''''') + N''',
    @subject = N''Préstamos | Recaudación por cliente - septiembre 2026'',
    @body = N''Se adjunta la recaudación por forma de pago y cliente.'',
    @execute_query_database = N''BD_PRESTAMOS_BANCARIOS'',
    @query = N''SET NOCOUNT ON;
        SELECT R.Mes, R.ClienteID, C.Nombre, R.CantidadPagos,
               R.RecaudadoTarjeta, R.RecaudadoDebito, R.RecaudadoSucursal,
               R.RecaudadoTransferencia, R.TotalRecaudado
        FROM dbo.RESUMEN_CLIENTE_MES AS R
        JOIN dbo.CLIENTES AS C ON C.ClienteID = R.ClienteID
        WHERE R.Mes = ''''20260901''''
        ORDER BY R.ClienteID;'',
    @attach_query_result_as_file = 1,
    @query_attachment_filename = N''Recaudacion_202609.txt'',
    @query_result_width = 500,
    @query_result_separator = ''|'',
    @append_query_error = 0;';

IF EXISTS (SELECT 1 FROM dbo.sysjobs WHERE name = N'LAB_PRESTAMOS_Recaudacion_202609')
    THROW 51057, N'El Job ya existe. Revisar sus pasos y programación con 05.3c.', 1;

DECLARE @Resultado int;
EXEC @Resultado = dbo.sp_add_job @job_name = N'LAB_PRESTAMOS_Recaudacion_202609',
     @description = N'Recarga septiembre de 2026 y envía la recaudación por cliente.',
     @enabled = 1, @job_id = @Job OUTPUT;
IF @Resultado <> 0 OR @Job IS NULL
    THROW 51058, N'No se pudo crear el Job.', 1;
EXEC dbo.sp_add_jobstep @job_id = @Job, @step_id = 1,
     @step_name = N'Recargar resumen de septiembre', @subsystem = N'TSQL',
     @database_name = N'BD_PRESTAMOS_BANCARIOS',
     @command = N'EXEC dbo.usp_RecargarResumenClienteMes @Mes = ''20260901'';',
     @on_success_action = 3, @on_fail_action = 2;
EXEC dbo.sp_add_jobstep @job_id = @Job, @step_id = 2,
     @step_name = N'Enviar recaudación', @subsystem = N'TSQL',
     @database_name = N'BD_PRESTAMOS_BANCARIOS', @command = @Comando,
     @on_success_action = 1, @on_fail_action = 2;
EXEC dbo.sp_add_jobserver @job_id = @Job, @server_name = N'(LOCAL)';
EXEC dbo.sp_add_jobschedule @job_id = @Job,
     @name = N'LAB_PRESTAMOS_Recaudacion_Prueba',
     @enabled = 0, @freq_type = 1, @active_start_date = @FechaInicial;

SELECT step_id AS Paso, step_name AS NombrePaso,
       on_success_action AS AccionExito, on_fail_action AS AccionFallo
FROM dbo.sysjobsteps WHERE job_id = @Job ORDER BY step_id;
GO

-- 05.3b Crear el Job de cartera (ventana C)
USE msdb;
GO
DECLARE @Perfil sysname = N'';            -- Escribir el perfil autorizado.
DECLARE @Destinatarios varchar(4000) = '';  -- Escribir el buzón autorizado.
DECLARE @Job uniqueidentifier, @Comando nvarchar(max);
DECLARE @FechaInicial int = CONVERT(int, CONVERT(char(8), DATEADD(day, 1, GETDATE()), 112));

IF NULLIF(TRIM(@Destinatarios), '') IS NULL
   OR NOT EXISTS (SELECT 1 FROM dbo.sysmail_profile WHERE name = @Perfil)
    THROW 51052, N'Indique el perfil y el buzón de prueba autorizados.', 1;

SET @Comando = N'EXEC msdb.dbo.sp_send_dbmail
    @profile_name = N''' + REPLACE(@Perfil, N'''', N'''''') + N''',
    @recipients = ''' + REPLACE(@Destinatarios, '''', '''''') + N''',
    @subject = N''Préstamos | Cartera por cliente y estado'',
    @body = N''Se adjunta el reporte de préstamos activos y cancelados.'',
    @execute_query_database = N''BD_PRESTAMOS_BANCARIOS'',
    @query = N''SET NOCOUNT ON;
        SELECT R.ClienteID, C.Nombre, R.Estado, R.CantidadPrestamos, R.SaldoPendiente
        FROM dbo.vw_ReporteCarteraCliente AS R
        JOIN dbo.CLIENTES AS C ON C.ClienteID = R.ClienteID
        ORDER BY R.ClienteID, R.Estado;'',
    @attach_query_result_as_file = 1,
    @query_attachment_filename = N''Cartera_Cliente_Estado.txt'',
    @query_result_width = 500,
    @query_result_separator = ''|'',
    @append_query_error = 0;';

IF EXISTS (SELECT 1 FROM dbo.sysjobs WHERE name = N'LAB_PRESTAMOS_Cartera')
    THROW 51057, N'El Job ya existe. Revisar sus pasos y programación con 05.3c.', 1;

DECLARE @Resultado int;
EXEC @Resultado = dbo.sp_add_job @job_name = N'LAB_PRESTAMOS_Cartera',
     @description = N'Genera y envía el saldo pendiente por cliente y estado.',
     @enabled = 1, @job_id = @Job OUTPUT;
IF @Resultado <> 0 OR @Job IS NULL
    THROW 51058, N'No se pudo crear el Job.', 1;
EXEC dbo.sp_add_jobstep @job_id = @Job, @step_id = 1,
     @step_name = N'Generar cartera por cliente y estado', @subsystem = N'TSQL',
     @database_name = N'BD_PRESTAMOS_BANCARIOS',
     @command = N'SELECT * FROM dbo.vw_ReporteCarteraCliente ORDER BY ClienteID, Estado;',
     @flags = 8, @on_success_action = 3, @on_fail_action = 2;
EXEC dbo.sp_add_jobstep @job_id = @Job, @step_id = 2,
     @step_name = N'Enviar cartera', @subsystem = N'TSQL',
     @database_name = N'BD_PRESTAMOS_BANCARIOS', @command = @Comando,
     @on_success_action = 1, @on_fail_action = 2;
EXEC dbo.sp_add_jobserver @job_id = @Job, @server_name = N'(LOCAL)';
EXEC dbo.sp_add_jobschedule @job_id = @Job,
     @name = N'LAB_PRESTAMOS_Cartera_Prueba',
     @enabled = 0, @freq_type = 1, @active_start_date = @FechaInicial;

SELECT step_id AS Paso, step_name AS NombrePaso,
       on_success_action AS AccionExito, on_fail_action AS AccionFallo
FROM dbo.sysjobsteps WHERE job_id = @Job ORDER BY step_id;
GO

-- 05.3c Verificar los Jobs, sus pasos y schedules
USE msdb;
GO
SELECT J.name AS Job, J.enabled AS Habilitado, P.step_id AS Paso,
       P.step_name AS NombrePaso, P.on_success_action AS AccionExito,
       P.on_fail_action AS AccionFallo
FROM dbo.sysjobs AS J
LEFT JOIN dbo.sysjobsteps AS P ON P.job_id = J.job_id
WHERE J.name IN (N'LAB_PRESTAMOS_Recaudacion_202609', N'LAB_PRESTAMOS_Cartera')
ORDER BY J.name, P.step_id;

SELECT J.name AS Job, S.name AS Schedule, S.enabled AS Habilitado
FROM dbo.sysjobs AS J
LEFT JOIN dbo.sysjobschedules AS JS ON JS.job_id = J.job_id
LEFT JOIN dbo.sysschedules AS S ON S.schedule_id = JS.schedule_id
WHERE J.name IN (N'LAB_PRESTAMOS_Recaudacion_202609', N'LAB_PRESTAMOS_Cartera')
ORDER BY J.name, S.name;
GO

-- 05.4a Ejecución manual. Esperar a que ambos terminen antes de programar.
USE msdb;
GO
IF OBJECT_ID(N'tempdb..#InicioPruebaJobs') IS NOT NULL DROP TABLE #InicioPruebaJobs;
SELECT GETDATE() AS Inicio INTO #InicioPruebaJobs;

EXEC dbo.sp_start_job @job_name = N'LAB_PRESTAMOS_Recaudacion_202609';
EXEC dbo.sp_start_job @job_name = N'LAB_PRESTAMOS_Cartera';
GO

-- 05.4b Una ejecución programada por Job, a +5 y +8 minutos en hora de la instancia.
USE msdb;
GO
DECLARE @FechaRecaudacion datetime = DATEADD(minute, 5, GETDATE());
DECLARE @FechaCartera datetime = DATEADD(minute, 8, GETDATE());
DECLARE @DiaR int = CONVERT(int, CONVERT(char(8), @FechaRecaudacion, 112));
DECLARE @DiaC int = CONVERT(int, CONVERT(char(8), @FechaCartera, 112));
DECLARE @HoraR int = DATEPART(hour, @FechaRecaudacion) * 10000
                    + DATEPART(minute, @FechaRecaudacion) * 100;
DECLARE @HoraC int = DATEPART(hour, @FechaCartera) * 10000
                    + DATEPART(minute, @FechaCartera) * 100;

EXEC dbo.sp_update_schedule @name = N'LAB_PRESTAMOS_Recaudacion_Prueba',
     @enabled = 1, @active_start_date = @DiaR, @active_start_time = @HoraR;
EXEC dbo.sp_update_schedule @name = N'LAB_PRESTAMOS_Cartera_Prueba',
     @enabled = 1, @active_start_date = @DiaC, @active_start_time = @HoraC;

SELECT name AS Schedule, enabled AS Habilitado, freq_type AS Frecuencia,
       active_start_date AS Fecha, active_start_time AS Hora
FROM dbo.sysschedules
WHERE name IN (N'LAB_PRESTAMOS_Recaudacion_Prueba', N'LAB_PRESTAMOS_Cartera_Prueba')
ORDER BY active_start_date, active_start_time;
GO

-- 05.5a Ver el historial de los Jobs
USE msdb;
GO
DECLARE @Desde datetime = '20000101';
IF OBJECT_ID(N'tempdb..#InicioPruebaJobs') IS NOT NULL
    SELECT @Desde = DATEADD(second, -1, Inicio) FROM #InicioPruebaJobs;

SELECT J.name AS Job, H.step_id AS Paso, H.step_name AS NombrePaso,
       dbo.agent_datetime(H.run_date, H.run_time) AS Inicio,
       H.run_status AS Estado, H.message AS Mensaje
FROM dbo.sysjobhistory AS H
JOIN dbo.sysjobs AS J ON J.job_id = H.job_id
WHERE J.name IN (N'LAB_PRESTAMOS_Recaudacion_202609', N'LAB_PRESTAMOS_Cartera')
  AND H.run_date >= CONVERT(int, CONVERT(char(8), @Desde, 112))
ORDER BY H.instance_id DESC;

GO

-- 05.5b Ver los mensajes y eventos de Database Mail
USE msdb;
GO
SELECT mailitem_id, subject, sent_status, send_request_date, sent_date
FROM dbo.sysmail_allitems
WHERE subject IN (N'Préstamos | Recaudación por cliente - septiembre 2026',
                  N'Préstamos | Cartera por cliente y estado')
ORDER BY mailitem_id DESC;

SELECT E.log_date, E.event_type, E.mailitem_id, E.description
FROM dbo.sysmail_event_log AS E
LEFT JOIN dbo.sysmail_allitems AS M ON M.mailitem_id = E.mailitem_id
WHERE (M.subject IN (N'Préstamos | Recaudación por cliente - septiembre 2026',
                     N'Préstamos | Cartera por cliente y estado') OR E.mailitem_id IS NULL)
ORDER BY E.log_date DESC;

GO

-- 05.5c Verificar los totales de los dos reportes
USE msdb;
GO
SELECT COUNT(*) AS FilasCliente, SUM(CantidadPagos) AS Pagos,
       SUM(RecaudadoTarjeta) AS Tarjeta, SUM(RecaudadoDebito) AS Debito,
       SUM(RecaudadoSucursal) AS Sucursal, SUM(RecaudadoTransferencia) AS Transferencia,
       SUM(TotalRecaudado) AS Total
FROM BD_PRESTAMOS_BANCARIOS.dbo.RESUMEN_CLIENTE_MES WHERE Mes = '20260901';

SELECT Estado, COUNT(*) AS FilasClienteEstado, SUM(CantidadPrestamos) AS Prestamos,
       SUM(SaldoPendiente) AS Saldo
FROM BD_PRESTAMOS_BANCARIOS.dbo.vw_ReporteCarteraCliente GROUP BY Estado ORDER BY Estado;
GO

-- 05.6a Deshabilitar los dos schedules
USE msdb;
GO
EXEC dbo.sp_update_schedule @name = N'LAB_PRESTAMOS_Recaudacion_Prueba', @enabled = 0;
EXEC dbo.sp_update_schedule @name = N'LAB_PRESTAMOS_Cartera_Prueba', @enabled = 0;

SELECT name AS Schedule, enabled AS Habilitado FROM dbo.sysschedules
WHERE name IN (N'LAB_PRESTAMOS_Recaudacion_Prueba', N'LAB_PRESTAMOS_Cartera_Prueba');
GO

-- 05.6b Restaurar la configuración de correo en la ventana C
USE master;
GO
-- Ejecutar la restauración después de que Database Mail termine de procesar los envíos.
IF OBJECT_ID(N'tempdb..#EstadoCorreo') IS NULL
    THROW 51056, N'Use la ventana que conserva el estado inicial del correo.', 1;

DECLARE @CorreoInicial int = (
    SELECT EnUsoInicial FROM #EstadoCorreo WHERE name = 'Database Mail XPs'
);
DECLARE @AvanzadasInicial int = (
    SELECT EnUsoInicial FROM #EstadoCorreo WHERE name = 'show advanced options'
);
IF EXISTS (SELECT 1 FROM #EstadoCorreo WHERE CambioAutorizado = 1)
   AND @CorreoInicial <> (SELECT CONVERT(int, value_in_use) FROM sys.configurations
                          WHERE name = 'Database Mail XPs')
BEGIN
    EXEC sys.sp_configure 'show advanced options', 1;
    RECONFIGURE;
    EXEC sys.sp_configure 'Database Mail XPs', @CorreoInicial;
    RECONFIGURE;
END;

IF EXISTS (SELECT 1 FROM #EstadoCorreo WHERE CambioAutorizado = 1)
   AND @AvanzadasInicial <> (SELECT CONVERT(int, value_in_use) FROM sys.configurations
                             WHERE name = 'show advanced options')
BEGIN
    EXEC sys.sp_configure 'show advanced options', @AvanzadasInicial;
    RECONFIGURE;
END;

SELECT C.name, E.ValorInicial, C.value AS ValorFinal, E.EnUsoInicial, C.value_in_use AS EnUsoFinal
FROM sys.configurations AS C JOIN #EstadoCorreo AS E ON E.name = C.name;

-- Si se inició Agent para la prueba y su estado inicial era detenido, restaurarlo con autorización.
-- Conservar el historial y verificar en el buzón autorizado si se recibieron los adjuntos.
SELECT servicename, status_desc
FROM sys.dm_server_services WHERE servicename LIKE N'SQL Server Agent (%)';
GO

-- 06. Extended Events
-- Usar tres ventanas independientes. Conservar la ventana C hasta 08.5.

-- 06.1 Crear e iniciar la sesión (C). El Motor necesita escritura en C:\LAB_PRESTAMOS.
USE BD_PRESTAMOS_BANCARIOS;
GO
IF EXISTS (SELECT 1 FROM sys.server_event_sessions WHERE name = 'LAB_PRESTAMOS_XE')
    THROW 51060, N'LAB_PRESTAMOS_XE ya existe.', 1;

DROP TABLE IF EXISTS #InicioXE;
SELECT SYSUTCDATETIME() AS InicioUTC INTO #InicioXE;

DECLARE @DDL nvarchar(max) = N'
CREATE EVENT SESSION LAB_PRESTAMOS_XE ON SERVER
ADD EVENT sqlserver.sql_batch_completed
(
    ACTION(sqlserver.database_id, sqlserver.session_id, sqlserver.sql_text)
    WHERE ([duration] > (1000000) AND [sqlserver].[database_id] = (' 
    + CONVERT(nvarchar(12), DB_ID()) + N'))
),
ADD EVENT sqlserver.blocked_process_report,
ADD EVENT sqlserver.lock_timeout_greater_than_0
(
    ACTION(sqlserver.database_id, sqlserver.session_id, sqlserver.sql_text)
    WHERE ([sqlserver].[database_id] = (' + CONVERT(nvarchar(12), DB_ID()) + N'))
),
ADD EVENT sqlserver.xml_deadlock_report
ADD TARGET package0.event_file
(
    SET filename = N''C:\LAB_PRESTAMOS\LAB_PRESTAMOS_XE.xel'',
        max_file_size = (20), max_rollover_files = (4)
)
WITH (MAX_DISPATCH_LATENCY = 5 SECONDS, STARTUP_STATE = OFF);';

EXEC sys.sp_executesql @DDL;
ALTER EVENT SESSION LAB_PRESTAMOS_XE ON SERVER STATE = START;

SELECT E.name AS Sesion, V.name AS Evento, V.predicate AS Predicado
FROM sys.server_event_sessions AS E
JOIN sys.server_event_session_events AS V ON V.event_session_id = E.event_session_id
WHERE E.name = N'LAB_PRESTAMOS_XE'
ORDER BY V.name;

SELECT X.name AS SesionActiva, T.target_name AS Destino,
       TRY_CONVERT(xml, T.target_data) AS ConfiguracionDestino
FROM sys.dm_xe_sessions AS X
JOIN sys.dm_xe_session_targets AS T ON T.event_session_address = X.address
WHERE X.name = N'LAB_PRESTAMOS_XE';
GO

-- 06.2a Lote breve (ventana C)
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT N'Prueba XE duración: breve' AS Prueba;
GO

-- 06.2b Lote de dos segundos (ventana C)
USE BD_PRESTAMOS_BANCARIOS;
GO
WAITFOR DELAY '00:00:02';
SELECT N'Prueba XE duración: dos segundos' AS Prueba;
GO

-- 06.3a Registrar el umbral inicial (ventana C)
USE master;
GO
DROP TABLE IF EXISTS #EstadoXE;
SELECT name, CONVERT(int, value_in_use) AS EnUsoInicial, CONVERT(bit, 0) AS CambioAutorizado
INTO #EstadoXE
FROM sys.configurations
WHERE name IN ('show advanced options', 'blocked process threshold (s)');
SELECT name, EnUsoInicial FROM #EstadoXE;
GO

-- 06.3b Cambiar el umbral a 10 segundos (ventana C, solo si está autorizado)
USE master;
GO
DECLARE @AutorizarUmbral bit = 0;  -- Cambiar a 1 si se autorizó el ajuste.
IF @AutorizarUmbral = 0
    THROW 51061, N'Conserve el umbral actual salvo autorización para ajustarlo.', 1;

IF EXISTS (SELECT 1 FROM sys.configurations
           WHERE name IN ('show advanced options', 'blocked process threshold (s)')
             AND value <> value_in_use)
    THROW 51061, N'Hay cambios de configuración pendientes.', 1;
DECLARE @Avanzadas int = (SELECT EnUsoInicial FROM #EstadoXE WHERE name = 'show advanced options');
UPDATE #EstadoXE SET CambioAutorizado = 1;
EXEC sys.sp_configure 'show advanced options', 1;
RECONFIGURE;
EXEC sys.sp_configure 'blocked process threshold (s)', 10;
RECONFIGURE;
EXEC sys.sp_configure 'show advanced options', @Avanzadas;
RECONFIGURE;
SELECT name, value_in_use AS ValorEnUso FROM sys.configurations
WHERE name = 'blocked process threshold (s)';
GO

-- 06.4 Registrar el saldo inicial (ventana C, antes que A y B)
USE BD_PRESTAMOS_BANCARIOS;
GO
DROP TABLE IF EXISTS #SaldoInicialBloqueo;
SELECT PrestamoID, SaldoPendiente AS SaldoInicial, Estado AS EstadoInicial
INTO #SaldoInicialBloqueo
FROM dbo.PRESTAMOS
WHERE PrestamoID = 3;

SELECT PrestamoID, SaldoInicial, EstadoInicial FROM #SaldoInicialBloqueo;
GO

-- 06.4a Bloquear el préstamo 3 (ventana A)
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT @@SPID AS SPID_A;
BEGIN TRAN;
UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
SET SaldoPendiente = SaldoPendiente - 1.00
WHERE PrestamoID = 3 AND SaldoPendiente > 1.00;

SELECT @@SPID AS SPID_A, PrestamoID, SaldoPendiente AS SaldoDuranteA
FROM dbo.PRESTAMOS WHERE PrestamoID = 3;
GO

-- 06.4b Solicitar el mismo préstamo (ventana B, con A abierta)
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT @@SPID AS SPID_B;
BEGIN TRAN;
UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
SET SaldoPendiente = SaldoPendiente - 2.00
WHERE PrestamoID = 3 AND SaldoPendiente > 2.00;
SELECT 'B terminó el UPDATE' AS Resultado, @@SPID AS SPID_B, PrestamoID, SaldoPendiente
FROM dbo.PRESTAMOS WHERE PrestamoID = 3;
GO

-- 06.4c Ventana C. Ejecutar mientras B está esperando. Reutilizable en 07 y 08.
USE BD_PRESTAMOS_BANCARIOS;
GO
DECLARE @Base int = DB_ID();

SELECT S.session_id AS SPID, R.blocking_session_id AS SPIDBloqueador,
       S.status AS EstadoSesion, R.status AS EstadoSolicitud, R.wait_type,
       R.wait_time AS EsperaMs, R.wait_resource, S.open_transaction_count AS Transacciones,
       T.text AS Lote
FROM sys.dm_exec_sessions AS S
LEFT JOIN sys.dm_exec_requests AS R ON R.session_id = S.session_id
OUTER APPLY sys.dm_exec_sql_text(R.sql_handle) AS T
WHERE S.is_user_process = 1 AND S.session_id <> @@SPID
  AND (S.database_id = @Base OR R.database_id = @Base)
ORDER BY S.session_id;

SELECT L.request_session_id AS SPID, L.resource_type AS TipoRecurso,
       L.resource_description AS Recurso, L.request_mode AS Modo, L.request_status AS Estado,
       O.name AS Objeto, I.name AS Indice
FROM sys.dm_tran_locks AS L
LEFT JOIN sys.partitions AS P ON P.hobt_id = L.resource_associated_entity_id
LEFT JOIN sys.objects AS O ON O.object_id = CASE WHEN L.resource_type = 'OBJECT'
                                   THEN TRY_CONVERT(int, L.resource_associated_entity_id)
                                   ELSE P.object_id END
LEFT JOIN sys.indexes AS I ON I.object_id = P.object_id AND I.index_id = P.index_id
WHERE L.resource_database_id = @Base AND L.request_session_id <> @@SPID
ORDER BY L.request_session_id, L.request_status, L.resource_type;
GO

-- 06.4d Ventana A y, cuando B termine, también en B.
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Con umbral habilitado, mantener abierta la espera al menos 20 segundos antes de revertir A.
DECLARE @Instruccion varchar(30) = 'Sin transacción abierta';
IF @@TRANCOUNT > 0
BEGIN
    ROLLBACK TRANSACTION;
    SET @Instruccion = 'ROLLBACK TRANSACTION';
END;
SELECT @@SPID AS SPID, @Instruccion AS Instruccion,
       @@TRANCOUNT AS TransaccionesPendientes;
GO

-- 06.4e Comparar el saldo final con el inicial (ventana C, después de revertir A y B)
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT P.PrestamoID, I.SaldoInicial, P.SaldoPendiente AS SaldoFinal,
       I.EstadoInicial, P.Estado AS EstadoFinal,
       P.SaldoPendiente - I.SaldoInicial AS Diferencia,
       CASE WHEN P.SaldoPendiente = I.SaldoInicial AND P.Estado = I.EstadoInicial
            THEN 'OK' ELSE 'REVISAR' END AS Conciliacion
FROM #SaldoInicialBloqueo AS I
JOIN dbo.PRESTAMOS AS P ON P.PrestamoID = I.PrestamoID;
GO

-- 06.5 Lectura de .xel (C). Esperar al menos cinco segundos tras la última prueba.
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Este bloque también se usa después de los ejercicios 07 y 08.
WITH Eventos AS (
    SELECT timestamp_utc, TRY_CONVERT(xml, event_data) AS EventoXML
    FROM sys.fn_xe_file_target_read_file(
        N'C:\LAB_PRESTAMOS\LAB_PRESTAMOS_XE*.xel', NULL, NULL, NULL)
    WHERE timestamp_utc >= (SELECT InicioUTC FROM #InicioXE)
)
SELECT timestamp_utc AS FechaUTC,
       EventoXML.value('(/event/@name)[1]', 'nvarchar(128)') AS Evento,
       EventoXML.value('(/event/action[@name="session_id"]/value/text())[1]', 'int') AS SPID,
       EventoXML.value('(/event/data[@name="duration"]/value/text())[1]', 'bigint') AS DuracionUs,
       CONVERT(decimal(20,3),
           EventoXML.value('(/event/data[@name="duration"]/value/text())[1]', 'bigint') / 1000.0)
           AS DuracionMs,
       EventoXML.value('(/event/action[@name="sql_text"]/value/text())[1]', 'nvarchar(max)') AS Lote,
       EventoXML
FROM Eventos
ORDER BY timestamp_utc DESC;

-- Reporte de bloqueo prolongado. Abrir EventoXML para revisar los procesos involucrados.
SELECT timestamp_utc AS FechaUTC, object_name AS Evento,
       TRY_CONVERT(xml, event_data) AS EventoXML
FROM sys.fn_xe_file_target_read_file(
    N'C:\LAB_PRESTAMOS\LAB_PRESTAMOS_XE*.xel', NULL, NULL, NULL)
WHERE object_name = N'blocked_process_report'
  AND timestamp_utc >= (SELECT InicioUTC FROM #InicioXE)
ORDER BY timestamp_utc DESC;
GO

-- 07. Ejercicio avanzado 1. Integridad de un lote de pagos

-- 07.1 Insertar tres abonos en una sola sentencia (ventana C)
USE BD_PRESTAMOS_BANCARIOS;
GO
SET XACT_ABORT ON;
BEGIN TRAN;

SELECT 'Antes' AS Momento, PrestamoID, SaldoPendiente, Estado
FROM dbo.PRESTAMOS WHERE PrestamoID IN (3, 4) ORDER BY PrestamoID;

INSERT INTO dbo.PAGOS (PagoID, PrestamoID, FechaPago, MontoPago, FormaPago)
VALUES (92011, 3, '20260930', 110.00, 'TARJETA'),
       (92012, 3, '20260930', 190.00, 'DEBITO_AUTO'),
       (92013, 4, '20260930', 250.00, 'SUCURSAL');

SELECT PrestamoID, COUNT(*) AS Pagos, SUM(MontoPago) AS TotalLote
FROM dbo.PAGOS WHERE PagoID IN (92011, 92012, 92013) GROUP BY PrestamoID;
SELECT 'Después del lote' AS Momento, PrestamoID, SaldoPendiente, Estado
FROM dbo.PRESTAMOS WHERE PrestamoID IN (3, 4) ORDER BY PrestamoID;
SELECT * FROM dbo.AUDITORIA_PRESTAMOS WHERE PrestamoID IN (3, 4) ORDER BY AuditoriaID;

IF @@TRANCOUNT > 0 ROLLBACK;
SET XACT_ABORT OFF;

SELECT 'Después de revertir' AS Momento, PrestamoID, SaldoPendiente, Estado
FROM dbo.PRESTAMOS WHERE PrestamoID IN (3, 4) ORDER BY PrestamoID;
SELECT COUNT(*) AS PagosPersistentes FROM dbo.PAGOS WHERE PagoID IN (92011, 92012, 92013);
SELECT COUNT(*) AS AuditoriasPersistentes FROM dbo.AUDITORIA_PRESTAMOS WHERE PrestamoID IN (3, 4);
GO

-- 07.2 Lote mixto: un abono válido y un sobrepago (C).
USE BD_PRESTAMOS_BANCARIOS;
GO
DECLARE @Saldo3 decimal(18,2), @Saldo4 decimal(18,2), @Sobrepago decimal(18,2);
DECLARE @Estado3 varchar(12), @Estado4 varchar(12), @AuditoriaInicial bigint;

SELECT @Saldo3 = SaldoPendiente, @Estado3 = Estado FROM dbo.PRESTAMOS WHERE PrestamoID = 3;
SELECT @Saldo4 = SaldoPendiente, @Estado4 = Estado FROM dbo.PRESTAMOS WHERE PrestamoID = 4;
SELECT @AuditoriaInicial = COALESCE(MAX(AuditoriaID), 0) FROM dbo.AUDITORIA_PRESTAMOS;
SET @Sobrepago = @Saldo4 + 1.00;

SELECT @Saldo3 AS Saldo3Antes, @Saldo4 AS Saldo4Antes,
       @Estado3 AS Estado3Antes, @Estado4 AS Estado4Antes, @Sobrepago AS AbonoInvalido,
       (SELECT COUNT(*) FROM dbo.PAGOS WHERE PagoID IN (92014, 92015)) AS PagosAntes,
       (SELECT COUNT(*) FROM dbo.AUDITORIA_PRESTAMOS WHERE PrestamoID IN (3, 4)) AS AuditoriasAntes;

BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO dbo.PAGOS (PagoID, PrestamoID, FechaPago, MontoPago, FormaPago)
    VALUES (92014, 3, '20260930', 100.00, 'TARJETA'),
           (92015, 4, '20260930', @Sobrepago, 'TRANSFERENCIA');
    ROLLBACK TRANSACTION;
    THROW 51071, N'La prueba debía rechazar el lote completo.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51041 THROW;
    SELECT ERROR_NUMBER() AS ErrorEsperado, ERROR_MESSAGE() AS Mensaje;
END CATCH;

SELECT P.PrestamoID, V.Saldo AS SaldoAntes, P.SaldoPendiente AS SaldoDespues,
       V.Estado AS EstadoAntes, P.Estado AS EstadoDespues
FROM dbo.PRESTAMOS AS P
JOIN (VALUES (3, @Saldo3, @Estado3), (4, @Saldo4, @Estado4))
    AS V(PrestamoID, Saldo, Estado) ON V.PrestamoID = P.PrestamoID
ORDER BY P.PrestamoID;

SELECT (SELECT COUNT(*) FROM dbo.PAGOS WHERE PagoID IN (92014, 92015)) AS PagosDelLote,
       (SELECT COUNT(*) FROM dbo.AUDITORIA_PRESTAMOS WHERE PrestamoID IN (3, 4)) AS AuditoriasDespues,
       (SELECT COUNT(*) FROM dbo.AUDITORIA_PRESTAMOS
        WHERE AuditoriaID > @AuditoriaInicial AND PrestamoID IN (3, 4)) AS AuditoriasDelLote;

GO

-- 07.3a Aplicar el primer abono y dejar abierta la transacción (ventana A)
USE BD_PRESTAMOS_BANCARIOS;
GO
DROP TABLE IF EXISTS #AbonoPrueba;
SELECT PrestamoID, SaldoPendiente AS SaldoInicial, Estado,
       ISNULL((SELECT MAX(AuditoriaID) FROM dbo.AUDITORIA_PRESTAMOS), 0) AS AuditoriaInicial
INTO #AbonoPrueba
FROM dbo.PRESTAMOS
WHERE PrestamoID = 3 AND SaldoPendiente > 4000 AND SaldoPendiente < 8000;

IF @@ROWCOUNT <> 1 OR EXISTS (SELECT 1 FROM dbo.PAGOS WHERE PagoID IN (92001, 92002))
    THROW 51074, N'Revise el saldo inicial y que los identificadores de prueba estén libres.', 1;

BEGIN TRY
    BEGIN TRAN;
    INSERT INTO dbo.PAGOS (PagoID, PrestamoID, FechaPago, MontoPago, FormaPago)
    VALUES (92001, 3, '20260930', 4000.00, 'TARJETA');

    SELECT @@SPID AS SPID_A, T.SaldoInicial, P.SaldoPendiente AS SaldoConPrimerAbono
    FROM #AbonoPrueba AS T JOIN dbo.PRESTAMOS AS P ON P.PrestamoID = T.PrestamoID;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

-- 07.3b Intentar el segundo abono durante la transacción de A (ventana B)
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT @@SPID AS SPID_B;
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO dbo.PAGOS (PagoID, PrestamoID, FechaPago, MontoPago, FormaPago)
    VALUES (92002, 3, '20260930', 4000.00, 'TRANSFERENCIA');
    ROLLBACK;
    THROW 51075, N'El segundo abono debía exceder el saldo disponible.', 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() <> 51041 THROW;
    SELECT ERROR_NUMBER() AS ErrorDetectado, ERROR_MESSAGE() AS Mensaje;
END CATCH;
SELECT PrestamoID, SaldoPendiente, Estado FROM dbo.PRESTAMOS WHERE PrestamoID = 3;
SELECT PagoID, PrestamoID, MontoPago FROM dbo.PAGOS WHERE PagoID IN (92001, 92002);
GO

-- 07.3c Confirmar el primer abono (ventana A)
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Primero observar la espera de B con 06.4c en la ventana C.
IF @@TRANCOUNT <> 1 OR OBJECT_ID('tempdb..#AbonoPrueba') IS NULL
    THROW 51076, N'Use la ventana A que conserva el primer abono.', 1;
COMMIT;
SELECT @@SPID AS SPID_A, @@TRANCOUNT AS TransaccionesPendientes;
GO

-- 07.4 Restaurar el préstamo y quitar solo el pago de prueba (ventana A, cuando B termine)
USE BD_PRESTAMOS_BANCARIOS;
GO
SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRAN;

    IF NOT EXISTS (
        SELECT 1 FROM dbo.PAGOS
        WHERE PagoID = 92001 AND PrestamoID = 3 AND MontoPago = 4000 AND FechaPago = '20260930'
    ) OR EXISTS (SELECT 1 FROM dbo.PAGOS WHERE PagoID = 92002)
        THROW 51078, N'El resultado de la prueba es distinto al previsto. Revise antes de restaurar.', 1;

    SELECT A.AuditoriaID, A.PrestamoID, A.SaldoAnterior, A.SaldoNuevo
    FROM dbo.AUDITORIA_PRESTAMOS AS A JOIN #AbonoPrueba AS T ON T.PrestamoID = A.PrestamoID
    WHERE A.AuditoriaID > T.AuditoriaInicial AND A.SaldoAnterior = T.SaldoInicial
      AND A.SaldoNuevo = T.SaldoInicial - 4000;

    DISABLE TRIGGER dbo.tr_Pagos_SoloInsercion ON dbo.PAGOS;
    DELETE dbo.PAGOS WHERE PagoID = 92001;
    ENABLE TRIGGER dbo.tr_Pagos_SoloInsercion ON dbo.PAGOS;

    DISABLE TRIGGER dbo.tr_Prestamos_Auditoria ON dbo.PRESTAMOS;
    UPDATE P SET SaldoPendiente = T.SaldoInicial, Estado = T.Estado
    FROM dbo.PRESTAMOS AS P JOIN #AbonoPrueba AS T ON T.PrestamoID = P.PrestamoID
    WHERE P.SaldoPendiente = T.SaldoInicial - 4000;
    IF @@ROWCOUNT <> 1 THROW 51078, N'El saldo cambió después de la prueba.', 1;
    ENABLE TRIGGER dbo.tr_Prestamos_Auditoria ON dbo.PRESTAMOS;

    DELETE A
    FROM dbo.AUDITORIA_PRESTAMOS AS A JOIN #AbonoPrueba AS T ON T.PrestamoID = A.PrestamoID
    WHERE A.AuditoriaID > T.AuditoriaInicial AND A.SaldoAnterior = T.SaldoInicial
      AND A.SaldoNuevo = T.SaldoInicial - 4000;
    IF @@ROWCOUNT <> 1 THROW 51079, N'Revise la auditoría del préstamo de prueba.', 1;

    COMMIT;
    SET XACT_ABORT OFF;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    SET XACT_ABORT OFF;
    THROW;
END CATCH;

SELECT PrestamoID, SaldoPendiente, Estado FROM dbo.PRESTAMOS WHERE PrestamoID = 3;
SELECT COUNT(*) AS TotalPagos FROM dbo.PAGOS;
SELECT COUNT(*) AS PagosDePrueba FROM dbo.PAGOS WHERE PagoID IN (92001, 92002);
SELECT COUNT(*) AS AuditoriasDePrueba
FROM dbo.AUDITORIA_PRESTAMOS AS A JOIN #AbonoPrueba AS T ON T.PrestamoID = A.PrestamoID
WHERE A.AuditoriaID > T.AuditoriaInicial;
SELECT name AS TriggerRestaurado, is_disabled AS Deshabilitado
FROM sys.triggers WHERE name IN ('tr_Pagos_SoloInsercion', 'tr_Prestamos_Auditoria');
GO

-- 08. Ejercicio avanzado 2. Diagnóstico de concurrencia y recuperación
-- Conservar la ventana C de la actividad 06. A y B deben estar sin transacciones pendientes.

-- 08.1a Tomar el préstamo 3 (ventana A)
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT @@SPID AS SPID_A;
BEGIN TRAN;
UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
SET SaldoPendiente = SaldoPendiente - 1.00
WHERE PrestamoID = 3 AND SaldoPendiente > 1.00;
GO

-- 08.1b Tomar el préstamo 4 (ventana B)
USE BD_PRESTAMOS_BANCARIOS;
GO
SET DEADLOCK_PRIORITY LOW;
SELECT @@SPID AS SPID_B;
BEGIN TRAN;
UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
SET SaldoPendiente = SaldoPendiente - 1.00
WHERE PrestamoID = 4 AND SaldoPendiente > 1.00;
GO

-- 08.1c Ventana A solicita el préstamo 4. La consulta queda esperando.
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Antes de 08.1d, en C ejecutar 06.4c para observar la espera A -> B.
BEGIN TRY
    UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
    SET SaldoPendiente = SaldoPendiente - 1.00
    WHERE PrestamoID = 4 AND Estado = 'ACTIVO' AND SaldoPendiente > 1.00;
    SELECT @@SPID AS SPID_A, N'A completó su segunda actualización' AS Resultado;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 1205 THROW;
    SELECT @@SPID AS SPID_A, ERROR_NUMBER() AS ErrorDetectado, ERROR_MESSAGE() AS Mensaje;
END CATCH;
GO

-- 08.1d Ventana B solicita el préstamo 3 y cierra el ciclo.
USE BD_PRESTAMOS_BANCARIOS;
GO
BEGIN TRY
    UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
    SET SaldoPendiente = SaldoPendiente - 1.00
    WHERE PrestamoID = 3 AND Estado = 'ACTIVO' AND SaldoPendiente > 1.00;
    SELECT @@SPID AS SPID_B, N'B completó su segunda actualización' AS Resultado;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET DEADLOCK_PRIORITY NORMAL;
    IF ERROR_NUMBER() <> 1205 THROW;
    SELECT @@SPID AS SPID_B, ERROR_NUMBER() AS ErrorDetectado, ERROR_MESSAGE() AS Mensaje,
           @@TRANCOUNT AS TransaccionesPendientes;
END CATCH;
SET DEADLOCK_PRIORITY NORMAL;
GO

-- 08.2 Ventana C. Leer el grafo después de que A y B terminen y se escriba el .xel.
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Si no se obtuvo 1205, revertir A y B y repetir el orden 08.1a, b, c y d.
-- En SSMS, abrir event_file > Ver datos de destino > xml_deadlock_report > gráfico.
WITH Grafos AS (
    SELECT timestamp_utc, TRY_CONVERT(xml, event_data) AS Evento
    FROM sys.fn_xe_file_target_read_file(
        N'C:\LAB_PRESTAMOS\LAB_PRESTAMOS_XE*.xel', NULL, NULL, NULL)
    WHERE object_name = N'xml_deadlock_report'
      AND timestamp_utc >= (SELECT InicioUTC FROM #InicioXE)
)
SELECT G.timestamp_utc AS FechaUTC,
       V.P.value('(@id)[1]', 'nvarchar(100)') AS IdVictima,
       P.S.value('(@spid)[1]', 'int') AS SPIDVictima,
       G.Evento.query('(/event/data[@name="xml_report"]/value/deadlock/process-list)[1]') AS Procesos,
       G.Evento.query('(/event/data[@name="xml_report"]/value/deadlock/resource-list)[1]') AS Recursos,
       G.Evento AS EventoCompleto
FROM Grafos AS G
CROSS APPLY G.Evento.nodes('/event/data[@name="xml_report"]/value/deadlock/victim-list/victimProcess') AS V(P)
CROSS APPLY G.Evento.nodes('/event/data[@name="xml_report"]/value/deadlock/process-list/process') AS P(S)
WHERE V.P.value('(@id)[1]', 'nvarchar(100)') = P.S.value('(@id)[1]', 'nvarchar(100)')
ORDER BY FechaUTC DESC;
GO

-- 08.3 Tiempo de espera de cinco segundos (ventana B)
USE BD_PRESTAMOS_BANCARIOS;
GO
-- Primero ejecutar 06.4a en A y conservar el bloqueo del préstamo 3.
SET LOCK_TIMEOUT 5000;
SELECT @@SPID AS SPID_B, @@LOCK_TIMEOUT AS TimeoutMs;
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
    SET SaldoPendiente = SaldoPendiente - 1.00
    WHERE PrestamoID = 3 AND Estado = 'ACTIVO' AND SaldoPendiente > 1.00;
    ROLLBACK TRANSACTION;
    THROW 51083, N'La prueba debía devolver 1222. Mantenga abierta la ventana A.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET LOCK_TIMEOUT -1;
    IF ERROR_NUMBER() <> 1222 THROW;
    SELECT @@SPID AS SPID_B, ERROR_NUMBER() AS ErrorEsperado, ERROR_MESSAGE() AS Mensaje,
           @@TRANCOUNT AS TransaccionesPendientes, @@LOCK_TIMEOUT AS TimeoutRestaurado;
END CATCH;
GO

-- Cuando B reciba 1222, revertir A con 06.4d.
-- En C, ejecutar 06.5 tras el despacho y localizar lock_timeout_greater_than_0 de B.
-- Pasar al orden consistente solo después de confirmar que A y B están libres.
GO

-- 08.4a Marcar el inicio de la prueba de orden común (ventana C)
USE BD_PRESTAMOS_BANCARIOS;
GO
DROP TABLE IF EXISTS #InicioOrdenConsistente;
SELECT SYSUTCDATETIME() AS InicioUTC INTO #InicioOrdenConsistente;
GO

-- 08.4b Tomar los préstamos 3 y 4 (ventana A)
USE BD_PRESTAMOS_BANCARIOS;
GO
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
    SET SaldoPendiente = SaldoPendiente - 1.00
    WHERE PrestamoID = 3 AND Estado = 'ACTIVO' AND SaldoPendiente > 1.00;
    UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
    SET SaldoPendiente = SaldoPendiente - 1.00
    WHERE PrestamoID = 4 AND Estado = 'ACTIVO' AND SaldoPendiente > 1.00;
    SELECT @@SPID AS SPID_A, N'A tomó 3 y después 4' AS Resultado;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

-- 08.4c Solicitar 3 y 4 en ese mismo orden (ventana B, con A abierta)
USE BD_PRESTAMOS_BANCARIOS;
GO
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
    SET SaldoPendiente = SaldoPendiente - 1.00
    WHERE PrestamoID = 3 AND Estado = 'ACTIVO' AND SaldoPendiente > 1.00;
    UPDATE dbo.PRESTAMOS WITH (ROWLOCK)
    SET SaldoPendiente = SaldoPendiente - 1.00
    WHERE PrestamoID = 4 AND Estado = 'ACTIVO' AND SaldoPendiente > 1.00;
    ROLLBACK TRANSACTION;
    SELECT @@SPID AS SPID_B, N'B completó 3 y 4 y revirtió' AS Resultado,
           @@TRANCOUNT AS TransaccionesPendientes;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

-- En C, ejecutar 06.4c para ver la espera en una sola dirección.
-- En A, revertir con 06.4d. Después B debe completar sus dos UPDATE y su ROLLBACK.
-- Política para el error 1205: reintentar la transacción completa hasta dos veces.
-- Esperar 200 ms y 400 ms, respectivamente. Al agotarse los intentos, registrar el fallo.
GO

-- 08.4d C. Ejecutar tras el despacho de los eventos, cuando A y B hayan terminado.
USE BD_PRESTAMOS_BANCARIOS;
GO
IF OBJECT_ID(N'tempdb..#InicioOrdenConsistente') IS NULL
    THROW 51084, N'Marque primero el inicio de la prueba de orden consistente.', 1;

SELECT M.InicioUTC, SYSUTCDATETIME() AS FinUTC,
       (SELECT COUNT(*) FROM sys.fn_xe_file_target_read_file(
            N'C:\LAB_PRESTAMOS\LAB_PRESTAMOS_XE*.xel', NULL, NULL, NULL)
        WHERE object_name = N'xml_deadlock_report' AND timestamp_utc >= M.InicioUTC
       ) AS InterbloqueosDelIntervalo
FROM #InicioOrdenConsistente AS M;
GO

-- 08.5a Cierre de A y B. Repetir en ambas ventanas de prueba.
USE BD_PRESTAMOS_BANCARIOS;
GO
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
SET LOCK_TIMEOUT -1;
SET DEADLOCK_PRIORITY NORMAL;
SELECT @@SPID AS SPID, @@TRANCOUNT AS TransaccionesPendientes, @@LOCK_TIMEOUT AS TimeoutMs,
       deadlock_priority AS Prioridad
FROM sys.dm_exec_sessions WHERE session_id = @@SPID;
GO

-- 08.5b Ventana C. Tras guardar la evidencia, detener XE y verificar la restauración.
USE master;
GO
IF OBJECT_ID(N'tempdb..#EstadoXE') IS NOT NULL
BEGIN
    DECLARE @UmbralInicial int = (
        SELECT EnUsoInicial FROM #EstadoXE WHERE name = 'blocked process threshold (s)'
    );
    DECLARE @MostrarInicial int = (
        SELECT EnUsoInicial FROM #EstadoXE WHERE name = 'show advanced options'
    );

    IF EXISTS (SELECT 1 FROM #EstadoXE WHERE CambioAutorizado = 1)
       AND @UmbralInicial <> (SELECT CONVERT(int, value_in_use) FROM sys.configurations
                           WHERE name = 'blocked process threshold (s)')
    BEGIN
        EXEC sys.sp_configure 'show advanced options', 1;
        RECONFIGURE;
        EXEC sys.sp_configure 'blocked process threshold (s)', @UmbralInicial;
        RECONFIGURE;
    END;

    IF EXISTS (SELECT 1 FROM #EstadoXE WHERE CambioAutorizado = 1)
       AND @MostrarInicial <> (SELECT CONVERT(int, value_in_use) FROM sys.configurations
                            WHERE name = 'show advanced options')
    BEGIN
        EXEC sys.sp_configure 'show advanced options', @MostrarInicial;
        RECONFIGURE;
    END;

    SELECT C.name, E.EnUsoInicial, C.value_in_use AS EnUsoFinal
    FROM sys.configurations AS C JOIN #EstadoXE AS E ON E.name = C.name;
END;

IF EXISTS (SELECT 1 FROM sys.dm_xe_sessions WHERE name = N'LAB_PRESTAMOS_XE')
    ALTER EVENT SESSION LAB_PRESTAMOS_XE ON SERVER STATE = STOP;

SELECT N'LAB_PRESTAMOS_XE' AS Sesion,
       CASE WHEN EXISTS (SELECT 1 FROM sys.dm_xe_sessions WHERE name = N'LAB_PRESTAMOS_XE')
            THEN N'ACTIVA' ELSE N'DETENIDA' END AS Estado;
GO

-- 08.5c Ventana C. Comprobación final de saldos y de pagos.
USE BD_PRESTAMOS_BANCARIOS;
GO
SELECT PrestamoID, SaldoPendiente, Estado FROM dbo.PRESTAMOS
WHERE PrestamoID IN (3, 4) ORDER BY PrestamoID;
SELECT COUNT(*) AS CantidadPagos, SUM(MontoPago) AS TotalPagado FROM dbo.PAGOS;
SELECT COUNT(*) AS TotalAuditorias FROM dbo.AUDITORIA_PRESTAMOS;
GO

-- Restablecer la ejecución normal si se abrió el archivo completo con F5.
SET NOEXEC OFF;
GO
