SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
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



INSERT dbo.STG_CLIENTES VALUES
    (1,N'Cliente Demo Uno','DEMO-001','uno@example.com'),
    (2,N'Cliente Demo Dos','DEMO-002','dos@example.com');
INSERT dbo.STG_PRESTAMOS VALUES
    (1,1,'2026-09-01',1000),(2,2,'2026-09-02',1500),
    (3,1,'2026-09-03',2000),(4,2,'2026-09-04',1800);
INSERT dbo.STG_PAGOS VALUES
    (1,1,'2026-09-10',200,'SUCURSAL'),(2,2,'2026-09-11',300,'TRANSFERENCIA'),
    (3,3,'2026-09-12',400,'SUCURSAL'),(4,4,'2026-09-13',500,'TRANSFERENCIA');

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



