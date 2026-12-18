/*
UNIVERSIDAD AMERICANA - Administración y Gestión de Bases de Datos
Segundo Corte Evaluativo | Rolando Enrique Mayorga Mena
Docente: MSc. Darwing José Jaime Vallejos | Grupo: 2
Fecha: 26 de octubre de 2026

GUÍA DE EJECUCIÓN
  Extraer los tres TXT en C:\ExamenPagos\, sin cambiar sus nombres.
  Conectarse a la instancia indicada y ejecutar los bloques 00 a 11.
  Seleccionar cada bloque completo, incluidos sus GO y sus ROLLBACK.
  Si cambia la ubicación de los TXT, ajustar @Carpeta en el bloque 03.

ESTRUCTURA 
  MES CHAR(8), CTE VARCHAR(30), TIPO_DOC VARCHAR(30), FORMA_P VARCHAR(30),
  IMPORTEPAGO DECIMAL(18,4). Las cinco columnas son NOT NULL.
  MES conserva AAAAMMDD como texto. CTE conserva códigos y ceros iniciales.

CONTROL DE LONGITUD
  Nueve filas del TXT tienen FORMA_P de 40 caracteres y no caben en los
  30 exigidos por la guía. Se conservan completas en PAGOS_RECHAZADOS.
  No se truncan, no se recodifican y no se amplía el campo sin indicación.
  PAGOS: 501591 filas, suma 19088699.3794.
  Rechazados: 9 filas, suma 346.3874.
  Conciliación: 501600 filas, suma 19089045.7668.
  Los totales son sumas literales de los importes suministrados.
  No se interpreta el signo contable a partir de TIPO_DOC.

REQUISITOS
  SQL Server 2016 SP1 o posterior; permisos de creación, carga y consulta
  de metadatos. El servicio SQL Server necesita leer la carpeta de datos.
  Se verificaron la sintaxis y los archivos originales. Los resultados
  del servidor se comprueban al ejecutar los bloques y tomar capturas.
*/

/* ==================== INICIO 00 | Entorno y base ==================== */
USE [master];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_ID(N'Pagos') IS NULL
BEGIN
    EXEC(N'CREATE DATABASE [Pagos];');
    PRINT N'Base de datos creada.';
END
ELSE PRINT N'La base de datos ya existe.';
GO
USE [Pagos];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SELECT @@SERVERNAME AS Instancia, DB_NAME() AS BaseActiva,
       SERVERPROPERTY('ProductVersion') AS VersionSQL,
       SERVERPROPERTY('Edition') AS Edicion;
/* ==================== FIN 00 ==================== */
GO

/* ==================== INICIO Evidencia 05 | Migración DDL Idempotente ==================== */
USE [Pagos];
GO
IF OBJECT_ID(N'dbo.PAGOS_CARGAS_V2', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.PAGOS_CARGAS_V2
    (
        Archivo VARCHAR(128) NOT NULL PRIMARY KEY,
        Periodo CHAR(6) NOT NULL,
        FilasLeidas INT NOT NULL,
        FilasAceptadas INT NOT NULL,
        FilasRechazadas INT NOT NULL,
        TotalFuente DECIMAL(38,4) NOT NULL,
        FechaCarga DATETIME2(0) NOT NULL DEFAULT SYSDATETIME()
    );
END;
IF OBJECT_ID(N'dbo.PAGOS_RECHAZADOS', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.PAGOS_RECHAZADOS
    (
        Archivo VARCHAR(128) NOT NULL,
        MES VARCHAR(50) NULL,
        CTE VARCHAR(100) NULL,
        TIPO_DOC VARCHAR(100) NULL,
        FORMA_P VARCHAR(150) NULL,
        IMPORTEPAGO VARCHAR(100) NULL,
        Motivo VARCHAR(200) NOT NULL
    );
END;

-- Migración de la estructura anterior, únicamente si coincide con ella.
IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID(N'dbo.PAGOS') AND name = N'MES'
             AND system_type_id = TYPE_ID(N'date'))
BEGIN
    IF @@TRANCOUNT <> 0 THROW 51001, 'Hay una transacción abierta.', 1;
    IF OBJECT_ID(N'dbo.PAGOS_RESPALDO_V1', N'U') IS NOT NULL
        THROW 51002, 'Ya existe el respaldo anterior. Revise antes de migrar.', 1;
    IF (SELECT COUNT(*) FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.PAGOS')) <> 5
       OR NOT EXISTS (SELECT 1 FROM sys.columns
                      WHERE object_id = OBJECT_ID(N'dbo.PAGOS') AND name = N'CTE'
                        AND system_type_id = TYPE_ID(N'bigint'))
        THROW 51003, 'La estructura existente no corresponde a la versión anterior.', 1;
    IF EXISTS
    (
        SELECT 1 FROM sys.sql_expression_dependencies AS d
        JOIN sys.objects AS o ON o.object_id = d.referencing_id
        WHERE d.referenced_id = OBJECT_ID(N'dbo.PAGOS')
          AND o.name NOT IN (N'ufn_ObtenerPagosPorForma', N'ufn_ResumenPagosAbonado',
                             N'usp_RegistrarPago', N'usp_AnularPago')
    ) OR EXISTS (SELECT 1 FROM sys.foreign_keys
                 WHERE referenced_object_id = OBJECT_ID(N'dbo.PAGOS')
                    OR parent_object_id = OBJECT_ID(N'dbo.PAGOS'))
      OR EXISTS (SELECT 1 FROM sys.triggers WHERE parent_id = OBJECT_ID(N'dbo.PAGOS'))
        THROW 51004, 'Hay dependencias adicionales. La tabla se conserva sin migrar.', 1;
    IF EXISTS (SELECT 1 FROM dbo.PAGOS_CARGAS_V2)
       OR EXISTS (SELECT 1 FROM dbo.PAGOS_RECHAZADOS)
        THROW 51005, 'Ya existen controles de la nueva carga. Revise la migración.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;
        IF OBJECT_ID(N'dbo.ufn_ObtenerPagosPorForma', N'IF') IS NOT NULL
            DROP FUNCTION dbo.ufn_ObtenerPagosPorForma;
        IF OBJECT_ID(N'dbo.ufn_ResumenPagosAbonado', N'TF') IS NOT NULL
            DROP FUNCTION dbo.ufn_ResumenPagosAbonado;
        EXEC sys.sp_rename N'dbo.PAGOS', N'PAGOS_RESPALDO_V1', N'OBJECT';
        EXEC(N'CREATE TABLE dbo.PAGOS (
             MES CHAR(8) NOT NULL, CTE VARCHAR(30) NOT NULL,
             TIPO_DOC VARCHAR(30) NOT NULL, FORMA_P VARCHAR(30) NOT NULL,
             IMPORTEPAGO DECIMAL(18,4) NOT NULL);');

        -- Consultas separadas para resolver los nombres después del cambio.
        EXEC(N'INSERT dbo.PAGOS(MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO)
             SELECT CONVERT(CHAR(8), MES, 112), CONVERT(VARCHAR(30), CTE),
                    TIPO_DOC, FORMA_P, IMPORTEPAGO
             FROM dbo.PAGOS_RESPALDO_V1
             WHERE DATALENGTH(TIPO_DOC) <= 30 AND DATALENGTH(FORMA_P) <= 30;');

        EXEC(N'INSERT dbo.PAGOS_RECHAZADOS
             (Archivo, MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO, Motivo)
             SELECT CASE CONVERT(CHAR(6), MES, 112)
                     WHEN ''202607'' THEN ''PAGOS_JULIO.txt''
                     WHEN ''202608'' THEN ''PAGOS_AGOSTO.txt''
                     WHEN ''202609'' THEN ''PAGOS_Septiembre.txt''
                     ELSE ''MIGRACION_SIN_ARCHIVO'' END,
                    CONVERT(CHAR(8), MES, 112), CONVERT(VARCHAR(100), CTE),
                    TIPO_DOC, FORMA_P, CONVERT(VARCHAR(100), IMPORTEPAGO),
                    ''Longitud superior a VARCHAR(30).''
             FROM dbo.PAGOS_RESPALDO_V1
             WHERE DATALENGTH(TIPO_DOC) > 30 OR DATALENGTH(FORMA_P) > 30;');

        EXEC(N'INSERT dbo.PAGOS_CARGAS_V2
             (Archivo, Periodo, FilasLeidas, FilasAceptadas, FilasRechazadas, TotalFuente)
             SELECT CASE CONVERT(CHAR(6), MES, 112)
                     WHEN ''202607'' THEN ''PAGOS_JULIO.txt''
                     WHEN ''202608'' THEN ''PAGOS_AGOSTO.txt''
                     WHEN ''202609'' THEN ''PAGOS_Septiembre.txt''
                     ELSE ''MIGRACION_SIN_ARCHIVO'' END,
                    CONVERT(CHAR(6), MES, 112), COUNT(*),
                    SUM(CASE WHEN DATALENGTH(TIPO_DOC) <= 30
                              AND DATALENGTH(FORMA_P) <= 30 THEN 1 ELSE 0 END),
                    SUM(CASE WHEN DATALENGTH(TIPO_DOC) > 30
                               OR DATALENGTH(FORMA_P) > 30 THEN 1 ELSE 0 END),
                    SUM(IMPORTEPAGO)
             FROM dbo.PAGOS_RESPALDO_V1 GROUP BY CONVERT(CHAR(6), MES, 112);');
        COMMIT TRANSACTION;
        PRINT N'Estructura actualizada. Se conservó un respaldo.';
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

IF OBJECT_ID(N'dbo.PAGOS', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.PAGOS
    (
        MES CHAR(8) NOT NULL,
        CTE VARCHAR(30) NOT NULL,
        TIPO_DOC VARCHAR(30) NOT NULL,
        FORMA_P VARCHAR(30) NOT NULL,
        IMPORTEPAGO DECIMAL(18,4) NOT NULL
    );
    PRINT N'Tabla creada.';
END
ELSE PRINT N'La tabla ya existe.';

IF (SELECT COUNT(*) FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.PAGOS')) <> 5
    THROW 51006, 'PAGOS debe tener exactamente cinco columnas.', 1;
IF EXISTS
(
    SELECT 1
    FROM (VALUES (N'MES', N'char', 8), (N'CTE', N'varchar', 30),
                 (N'TIPO_DOC', N'varchar', 30), (N'FORMA_P', N'varchar', 30),
                 (N'IMPORTEPAGO', N'decimal', 9)) AS e(Columna, Tipo, Longitud)
    LEFT JOIN sys.columns AS c ON c.object_id = OBJECT_ID(N'dbo.PAGOS') AND c.name = e.Columna
    LEFT JOIN sys.types AS t ON t.user_type_id = c.user_type_id
    WHERE c.column_id IS NULL OR t.name <> e.Tipo OR c.max_length <> e.Longitud
       OR c.is_nullable <> 0 OR (e.Tipo = N'decimal' AND (c.[precision] <> 18 OR c.[scale] <> 4))
)
    THROW 51007, 'Los tipos existentes no coinciden con la guía actualizada.', 1;

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.PAGOS') AND index_id = 1)
    CREATE CLUSTERED INDEX CX_PAGOS_MES_CTE ON dbo.PAGOS(MES, CTE);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.PAGOS') AND name = N'IX_PAGOS_CTE_MES')
    CREATE NONCLUSTERED INDEX IX_PAGOS_CTE_MES ON dbo.PAGOS(CTE, MES) INCLUDE (IMPORTEPAGO);

SELECT c.column_id AS Orden, c.name AS Columna, t.name AS Tipo,
       c.max_length AS LongitudBytes, c.[precision] AS [Precision],
       c.[scale] AS Escala, c.is_nullable AS PermiteNulos
FROM sys.columns AS c JOIN sys.types AS t ON t.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID(N'dbo.PAGOS') ORDER BY c.column_id;
/* ==================== FIN Evidencia 05 ==================== */
GO

/* ==================== INICIO Evidencia 06 | Extracción Automatizada del Diccionario de Datos ==================== */
USE [Pagos];
GO
-- ADD/UPDATE permite repetir las propiedades extendidas.
DECLARE @Descripciones TABLE
    (Orden INT, Columna SYSNAME, Descripcion NVARCHAR(500));
INSERT @Descripciones VALUES
 (1, N'MES', N'Fecha diaria en texto AAAAMMDD. Se valida su contenido al importar y registrar.'),
 (2, N'CTE', N'Código del cliente conservado como texto, incluidos sus ceros iniciales.'),
 (3, N'TIPO_DOC', N'Tipo documental original. No determina por sí solo el signo contable del importe.'),
 (4, N'FORMA_P', N'Forma de pago de hasta 30 caracteres. Las descripciones mayores se conservan en rechazados.'),
 (5, N'IMPORTEPAGO', N'Importe original en DECIMAL(18,4). Se conservan cuatro decimales y el valor suministrado.');

DECLARE @Orden INT = 1, @Columna SYSNAME, @Descripcion NVARCHAR(500);
WHILE @Orden <= 5
BEGIN
    SELECT @Columna = Columna, @Descripcion = Descripcion
    FROM @Descripciones WHERE Orden = @Orden;

    IF EXISTS (SELECT 1 FROM sys.extended_properties
               WHERE class = 1 AND major_id = OBJECT_ID(N'dbo.PAGOS')
                 AND minor_id = COLUMNPROPERTY(OBJECT_ID(N'dbo.PAGOS'), @Columna, 'ColumnId')
                 AND name = N'MS_Description')
        EXEC sys.sp_updateextendedproperty
             @name = N'MS_Description', @value = @Descripcion,
             @level0type = N'SCHEMA', @level0name = N'dbo',
             @level1type = N'TABLE', @level1name = N'PAGOS',
             @level2type = N'COLUMN', @level2name = @Columna;
    ELSE
        EXEC sys.sp_addextendedproperty
             @name = N'MS_Description', @value = @Descripcion,
             @level0type = N'SCHEMA', @level0name = N'dbo',
             @level1type = N'TABLE', @level1name = N'PAGOS',
             @level2type = N'COLUMN', @level2name = @Columna;
    SET @Orden += 1;
END;

SELECT SCHEMA_NAME(tb.schema_id) AS Esquema, tb.name AS Tabla,
       c.column_id AS Orden, c.name AS Columna,
       CASE WHEN ty.name IN (N'decimal', N'numeric')
            THEN ty.name + '(' + CONVERT(VARCHAR(3), c.[precision]) + ','
                 + CONVERT(VARCHAR(3), c.[scale]) + ')'
            WHEN ty.name IN (N'varchar', N'char')
            THEN ty.name + '(' + CONVERT(VARCHAR(5), c.max_length) + ')'
            ELSE ty.name END AS TipoCompleto,
       c.is_nullable AS PermiteNulos, c.is_identity AS EsIdentity,
       CONVERT(NVARCHAR(500), ep.value) AS Descripcion
FROM sys.tables AS tb
JOIN sys.columns AS c ON c.object_id = tb.object_id
JOIN sys.types AS ty ON ty.user_type_id = c.user_type_id
LEFT JOIN sys.extended_properties AS ep
  ON ep.class = 1 AND ep.major_id = c.object_id
 AND ep.minor_id = c.column_id AND ep.name = N'MS_Description'
WHERE tb.object_id = OBJECT_ID(N'dbo.PAGOS')
ORDER BY c.column_id;
/* ==================== FIN Evidencia 06 ==================== */
GO

/* ==================== INICIO 03 | Importación y control de rechazos ==================== */
USE [Pagos];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF @@TRANCOUNT <> 0 THROW 51008, 'Hay una transacción abierta.', 1;
DECLARE @Carpeta NVARCHAR(260) = N'C:\ExamenPagos\';
DECLARE @Archivos TABLE
 (Orden INT PRIMARY KEY, Archivo VARCHAR(128), Periodo CHAR(6),
  Esperadas INT, RechazosEsperados INT, TotalEsperado DECIMAL(18,4));
INSERT @Archivos VALUES
 (1, 'PAGOS_JULIO.txt', '202607', 205210, 4, 8305357.2314),
 (2, 'PAGOS_AGOSTO.txt', '202608', 132644, 2, 4765489.6255),
 (3, 'PAGOS_Septiembre.txt', '202609', 163746, 3, 6018198.9099);

DROP TABLE IF EXISTS #EntradaPagos;
CREATE TABLE #EntradaPagos
 (MES VARCHAR(50), CTE VARCHAR(100), TIPO_DOC VARCHAR(100),
  FORMA_P VARCHAR(150), IMPORTEPAGO VARCHAR(100));
DROP TABLE IF EXISTS #Clasificados;
CREATE TABLE #Clasificados
 (MES VARCHAR(50), CTE VARCHAR(100), TIPO_DOC VARCHAR(100),
  FORMA_P VARCHAR(150), IMPORTEPAGO VARCHAR(100), Motivo VARCHAR(200) NULL);

DECLARE @N INT = 1, @Archivo VARCHAR(128), @Periodo CHAR(6), @Esperadas INT,
        @RechazosEsperados INT, @TotalEsperado DECIMAL(18,4), @Total DECIMAL(38,4),
        @Leidas INT, @Aceptadas INT, @Rechazadas INT, @SQL NVARCHAR(MAX),
        @Ruta NVARCHAR(400), @Bloqueo INT;
WHILE @N <= 3
BEGIN
    SELECT @Archivo = Archivo, @Periodo = Periodo, @Esperadas = Esperadas,
           @RechazosEsperados = RechazosEsperados, @TotalEsperado = TotalEsperado
    FROM @Archivos WHERE Orden = @N;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC @Bloqueo = sys.sp_getapplock @Resource = N'Pagos.ImportacionV2',
             @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Bloqueo < 0 THROW 51009, 'No se pudo iniciar la carga exclusiva.', 1;
        IF EXISTS (SELECT 1 FROM dbo.PAGOS_CARGAS_V2 WHERE Archivo = @Archivo)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.PAGOS_CARGAS_V2 WHERE Archivo = @Archivo
                           AND FilasLeidas = @Esperadas AND FilasRechazadas = @RechazosEsperados
                           AND FilasAceptadas = @Esperadas - @RechazosEsperados
                           AND TotalFuente = @TotalEsperado)
                THROW 51010, 'La carga previa no coincide con el archivo original.', 1;
            PRINT N'Archivo ya cargado: ' + @Archivo;
            COMMIT TRANSACTION;
            SET @N += 1;
            CONTINUE;
        END;
        IF EXISTS (SELECT 1 FROM dbo.PAGOS WHERE LEFT(MES, 6) = @Periodo)
           OR EXISTS (SELECT 1 FROM dbo.PAGOS_RECHAZADOS WHERE Archivo = @Archivo)
            THROW 51011, 'Existen datos del archivo sin control de carga. Revise antes de duplicar.', 1;

        TRUNCATE TABLE #EntradaPagos;
        TRUNCATE TABLE #Clasificados;
        SET @Ruta = @Carpeta + @Archivo;
        SET @SQL = N'BULK INSERT #EntradaPagos FROM ''' + REPLACE(@Ruta, N'''', N'''''')
                 + N''' WITH (FIRSTROW = 2, FIELDTERMINATOR = ''|'',
                    ROWTERMINATOR = ''0x0a'', CODEPAGE = ''65001'',
                    DATAFILETYPE = ''char'', TABLOCK, MAXERRORS = 0);';
        EXEC sys.sp_executesql @SQL;
        UPDATE #EntradaPagos
        SET MES = LTRIM(RTRIM(MES)), CTE = LTRIM(RTRIM(CTE)),
            TIPO_DOC = LTRIM(RTRIM(TIPO_DOC)), FORMA_P = LTRIM(RTRIM(FORMA_P)),
            IMPORTEPAGO = LTRIM(RTRIM(REPLACE(IMPORTEPAGO, CHAR(13), '')));
        SELECT @Leidas = COUNT(*), @Total = SUM(TRY_CONVERT(DECIMAL(18,4), IMPORTEPAGO))
        FROM #EntradaPagos;
        IF @Leidas <> @Esperadas OR @Total IS NULL OR @Total <> @TotalEsperado
            THROW 51012, 'Conteo o importe diferentes del archivo original.', 1;

        INSERT #Clasificados
        SELECT MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO,
               CASE WHEN LEN(ISNULL(MES, '')) <> 8 OR MES LIKE '%[^0-9]%'
                          OR TRY_CONVERT(DATE, MES, 112) IS NULL OR LEFT(MES, 6) <> @Periodo
                         THEN 'Fecha inválida o fuera del período.'
                    WHEN NULLIF(CTE, '') IS NULL OR DATALENGTH(CTE) > 30
                         THEN 'CTE vacío o mayor de 30 caracteres.'
                    WHEN NULLIF(TIPO_DOC, '') IS NULL OR DATALENGTH(TIPO_DOC) > 30
                         THEN 'TIPO_DOC vacío o mayor de 30 caracteres.'
                    WHEN NULLIF(FORMA_P, '') IS NULL OR DATALENGTH(FORMA_P) > 30
                         THEN 'FORMA_P vacío o mayor de 30 caracteres.'
                    WHEN NULLIF(IMPORTEPAGO, '') IS NULL
                          OR TRY_CONVERT(DECIMAL(18,4), IMPORTEPAGO) IS NULL
                          OR TRY_CONVERT(DECIMAL(18,4), IMPORTEPAGO) <= 0
                         THEN 'Importe inválido o no positivo.'
                    ELSE NULL END
        FROM #EntradaPagos;
        SELECT @Aceptadas = COUNT(*) FROM #Clasificados WHERE Motivo IS NULL;
        SET @Rechazadas = @Leidas - @Aceptadas;
        IF @Rechazadas <> @RechazosEsperados
            THROW 51013, 'Los rechazos no corresponden con las nueve excepciones conocidas.', 1;

        INSERT dbo.PAGOS(MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO)
        SELECT CONVERT(CHAR(8), MES), CTE, TIPO_DOC, FORMA_P,
               CONVERT(DECIMAL(18,4), IMPORTEPAGO)
        FROM #Clasificados WHERE Motivo IS NULL;
        IF @@ROWCOUNT <> @Aceptadas THROW 51014, 'No se insertaron todas las filas válidas.', 1;
        INSERT dbo.PAGOS_RECHAZADOS(Archivo, MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO, Motivo)
        SELECT @Archivo, MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO, Motivo
        FROM #Clasificados WHERE Motivo IS NOT NULL;
        INSERT dbo.PAGOS_CARGAS_V2
             (Archivo, Periodo, FilasLeidas, FilasAceptadas, FilasRechazadas, TotalFuente)
        VALUES (@Archivo, @Periodo, @Leidas, @Aceptadas, @Rechazadas, @Total);
        COMMIT TRANSACTION;
        PRINT N'Carga finalizada: ' + @Archivo;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        SELECT @Archivo AS Archivo, ERROR_NUMBER() AS NumeroError, ERROR_MESSAGE() AS Mensaje;
        THROW;
    END CATCH;
    SET @N += 1;
END;
DROP TABLE #EntradaPagos;
DROP TABLE #Clasificados;
SELECT * FROM dbo.PAGOS_CARGAS_V2 ORDER BY Periodo;
SELECT Archivo, MES, CTE, FORMA_P, DATALENGTH(FORMA_P) AS Longitud,
       IMPORTEPAGO, Motivo FROM dbo.PAGOS_RECHAZADOS ORDER BY Archivo, MES, CTE;
/* ==================== FIN 03 ==================== */
GO

/* ==================== INICIO Evidencia 01 | Trazabilidad y Mapeo de Dependencias DDL ==================== */
USE [Pagos];
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
-- Objetos que ya no corresponden a la guía actualizada.
IF OBJECT_ID(N'dbo.ufn_ImportePagoDosDecimales', N'FN') IS NOT NULL
    DROP FUNCTION dbo.ufn_ImportePagoDosDecimales;
IF OBJECT_ID(N'dbo.ufn_ResumenPagosAbonado', N'TF') IS NOT NULL
    DROP FUNCTION dbo.ufn_ResumenPagosAbonado;
IF OBJECT_ID(N'dbo.usp_AnularPago', N'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_AnularPago;
GO
-- Vista de laboratorio solicitada para comprobar las dependencias.
CREATE OR ALTER VIEW dbo.vw_PagosDetalle
AS
    SELECT MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO FROM dbo.PAGOS;
GO

-- Ejercicio 3.1. Umbrales expresos de la guía: 20 y 10.
CREATE OR ALTER FUNCTION dbo.ufn_ClasificarImportePago
(@Importe DECIMAL(18,4))
RETURNS VARCHAR(10)
WITH SCHEMABINDING
AS
BEGIN
    RETURN CASE WHEN @Importe >= 20 THEN 'ALTO'
                WHEN @Importe >= 10 THEN 'MEDIO'
                ELSE 'BAJO' END;
END;
GO

-- Ejercicio 3.2. Fechas inicial y final inclusivas, en texto AAAAMMDD.
-- Las fechas almacenadas se validan antes de ingresar a PAGOS.
CREATE OR ALTER FUNCTION dbo.ufn_ObtenerPagosPorForma
(@FormaPago VARCHAR(30), @MesInicial CHAR(8), @MesFinal CHAR(8))
RETURNS TABLE
WITH SCHEMABINDING
AS
RETURN
(
    SELECT p.MES, p.CTE, p.TIPO_DOC, p.FORMA_P, p.IMPORTEPAGO
    FROM dbo.PAGOS AS p
    WHERE p.FORMA_P = @FormaPago
      AND p.MES >= @MesInicial AND p.MES <= @MesFinal
      AND @MesInicial <= @MesFinal
      AND TRY_CONVERT(DATE, @MesInicial, 112) IS NOT NULL
      AND TRY_CONVERT(DATE, @MesFinal, 112) IS NOT NULL
);
GO

-- Ejercicio 3.3. Se usan los mismos umbrales sobre el TOTAL del cliente:
-- ALTO >= 20, MEDIO >= 10 y < 20, BAJO < 10. Sin registros: total 0, BAJO.
-- El total conserva DECIMAL(38,4), sin reducirlo al tipo de un solo importe.
CREATE OR ALTER FUNCTION dbo.ufn_ResumenPagosCliente
(@CTE VARCHAR(30))
RETURNS @Resumen TABLE
(
    CTE VARCHAR(30),
    CantidadRegistros BIGINT,
    TotalImporte DECIMAL(38,4),
    Clasificacion VARCHAR(10)
)
WITH SCHEMABINDING
AS
BEGIN
    DECLARE @Cantidad BIGINT, @Total DECIMAL(38,4);
    SELECT @Cantidad = COUNT_BIG(*), @Total = ISNULL(SUM(IMPORTEPAGO), 0.0000)
    FROM dbo.PAGOS WHERE CTE = @CTE;
    INSERT INTO @Resumen
    VALUES (@CTE, @Cantidad, @Total,
            CASE WHEN @Total >= 20 THEN 'ALTO'
                 WHEN @Total >= 10 THEN 'MEDIO' ELSE 'BAJO' END);
    RETURN;
END;
GO
SELECT o.name AS Funcion, o.type AS Tipo, m.is_schema_bound AS SchemaBinding
FROM sys.objects AS o JOIN sys.sql_modules AS m ON m.object_id = o.object_id
WHERE o.schema_id = SCHEMA_ID(N'dbo') AND o.type IN ('FN', 'IF', 'TF')
  AND o.is_ms_shipped = 0 ORDER BY o.name;
SELECT TOP (10) * FROM dbo.vw_PagosDetalle ORDER BY MES, CTE, IMPORTEPAGO;
/* ==================== FIN Evidencia 01 ==================== */
GO

/* ==================== INICIO Evidencia 16 | Auditoría de Metadatos de Objetos Programables ==================== */
USE [Pagos];
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
-- Parámetros amplios para detectar longitudes inválidas antes de insertar.
CREATE OR ALTER PROCEDURE dbo.usp_RegistrarPago
    @MES VARCHAR(50), @CTE VARCHAR(100), @TIPO_DOC VARCHAR(100),
    @FORMA_P VARCHAR(150), @IMPORTEPAGO DECIMAL(18,4),
    @FilasInsertadas INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @TranInicial INT = @@TRANCOUNT;
    SET @FilasInsertadas = 0;
    BEGIN TRY
        IF @TranInicial = 0 BEGIN TRANSACTION;
        ELSE SAVE TRANSACTION RegistrarPago;
        SET @MES = LTRIM(RTRIM(@MES));
        SET @CTE = LTRIM(RTRIM(@CTE));
        SET @TIPO_DOC = LTRIM(RTRIM(@TIPO_DOC));
        SET @FORMA_P = LTRIM(RTRIM(@FORMA_P));
        IF LEN(ISNULL(@MES, '')) <> 8 OR @MES LIKE '%[^0-9]%'
           OR TRY_CONVERT(DATE, @MES, 112) IS NULL
            THROW 51101, 'MES debe ser una fecha válida con formato AAAAMMDD.', 1;
        IF NULLIF(@CTE, '') IS NULL OR DATALENGTH(@CTE) > 30
            THROW 51102, 'CTE debe contener entre 1 y 30 caracteres.', 1;
        IF NULLIF(@TIPO_DOC, '') IS NULL OR DATALENGTH(@TIPO_DOC) > 30
            THROW 51103, 'TIPO_DOC debe contener entre 1 y 30 caracteres.', 1;
        IF NULLIF(@FORMA_P, '') IS NULL OR DATALENGTH(@FORMA_P) > 30
            THROW 51104, 'FORMA_P debe contener entre 1 y 30 caracteres.', 1;
        IF @IMPORTEPAGO IS NULL OR @IMPORTEPAGO <= 0
            THROW 51105, 'El importe debe ser mayor que cero.', 1;
        IF EXISTS
        (
            SELECT 1 FROM dbo.PAGOS WITH (UPDLOCK, HOLDLOCK)
            WHERE MES = @MES AND CTE = @CTE AND TIPO_DOC = @TIPO_DOC
              AND FORMA_P = @FORMA_P AND IMPORTEPAGO = @IMPORTEPAGO
        )
            THROW 51106, 'Ya existe un movimiento con los mismos cinco valores.', 1;
        INSERT dbo.PAGOS(MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO)
        VALUES (@MES, @CTE, @TIPO_DOC, @FORMA_P, @IMPORTEPAGO);
        SET @FilasInsertadas = @@ROWCOUNT;
        IF @TranInicial = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        SET @FilasInsertadas = 0;
        IF @TranInicial = 0 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        ELSE IF @TranInicial > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION RegistrarPago;
        -- Una transacción exterior invalidada debe revertirse en el llamador.
        THROW;
    END CATCH;
END;
GO

-- El prefijo reservado evita aplicar este procedimiento a los clientes reales.
-- Si dos filas tienen los mismos valores, se rechaza la eliminación ambigua.
CREATE OR ALTER PROCEDURE dbo.usp_EliminarPagoLaboratorio
    @MES VARCHAR(50), @CTE VARCHAR(100), @TIPO_DOC VARCHAR(100),
    @FORMA_P VARCHAR(150), @IMPORTEPAGO DECIMAL(18,4),
    @FilasEliminadas INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @TranInicial INT = @@TRANCOUNT, @Coincidencias BIGINT;
    SET @FilasEliminadas = 0;
    BEGIN TRY
        IF @TranInicial = 0 BEGIN TRANSACTION;
        ELSE SAVE TRANSACTION EliminarPago;
        IF LEFT(ISNULL(@CTE, ''), 7) <> 'PRUEBA_'
            THROW 51201, 'La eliminación solo admite clientes de prueba con prefijo PRUEBA_.', 1;
        IF LEN(ISNULL(@MES, '')) <> 8 OR @MES LIKE '%[^0-9]%'
           OR TRY_CONVERT(DATE, @MES, 112) IS NULL
           OR DATALENGTH(@CTE) > 30
           OR NULLIF(@TIPO_DOC, '') IS NULL OR DATALENGTH(@TIPO_DOC) > 30
           OR NULLIF(@FORMA_P, '') IS NULL OR DATALENGTH(@FORMA_P) > 30
           OR @IMPORTEPAGO IS NULL OR @IMPORTEPAGO <= 0
            THROW 51202, 'Los cinco valores deben identificar un movimiento válido.', 1;
        SELECT @Coincidencias = COUNT_BIG(*)
        FROM dbo.PAGOS WITH (UPDLOCK, HOLDLOCK)
        WHERE MES = @MES AND CTE = @CTE AND TIPO_DOC = @TIPO_DOC
          AND FORMA_P = @FORMA_P AND IMPORTEPAGO = @IMPORTEPAGO;
        IF @Coincidencias = 0
            THROW 51203, 'El registro de prueba no existe o ya fue eliminado.', 1;
        IF @Coincidencias > 1
            THROW 51204, 'Hay varias filas iguales. No es posible identificar una sola.', 1;
        DELETE FROM dbo.PAGOS
        WHERE MES = @MES AND CTE = @CTE AND TIPO_DOC = @TIPO_DOC
          AND FORMA_P = @FORMA_P AND IMPORTEPAGO = @IMPORTEPAGO;
        SET @FilasEliminadas = @@ROWCOUNT;
        IF @FilasEliminadas <> 1 THROW 51205, 'La operación debe eliminar exactamente una fila.', 1;
        IF @TranInicial = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        SET @FilasEliminadas = 0;
        IF @TranInicial = 0 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        ELSE IF @TranInicial > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION EliminarPago;
        THROW;
    END CATCH;
END;
GO
SELECT name AS Procedimiento, type_desc AS Tipo FROM sys.objects
WHERE schema_id = SCHEMA_ID(N'dbo') AND is_ms_shipped = 0 AND type = 'P';
/* ==================== FIN Evidencia 16 ==================== */
GO

/* ==================== INICIO 06 | Conciliación de aceptados y rechazados ==================== */
USE [Pagos];
GO
SELECT LEFT(MES, 6) AS Periodo, COUNT_BIG(*) AS RegistrosAceptados,
       MIN(MES) AS PrimeraFecha, MAX(MES) AS UltimaFecha,
       SUM(IMPORTEPAGO) AS TotalAceptado
FROM dbo.PAGOS GROUP BY LEFT(MES, 6) ORDER BY Periodo;
SELECT Archivo, COUNT_BIG(*) AS RegistrosRechazados,
       SUM(CONVERT(DECIMAL(18,4), IMPORTEPAGO)) AS TotalRechazado
FROM dbo.PAGOS_RECHAZADOS GROUP BY Archivo ORDER BY Archivo;

DECLARE @Aceptadas BIGINT, @Rechazadas BIGINT,
        @TotalAceptado DECIMAL(38,4), @TotalRechazado DECIMAL(38,4);
SELECT @Aceptadas = COUNT_BIG(*), @TotalAceptado = SUM(IMPORTEPAGO) FROM dbo.PAGOS;
SELECT @Rechazadas = COUNT_BIG(*),
       @TotalRechazado = SUM(CONVERT(DECIMAL(18,4), IMPORTEPAGO)) FROM dbo.PAGOS_RECHAZADOS;
IF @Aceptadas <> 501591 OR @Rechazadas <> 9
    THROW 51301, 'El conteo no coincide con las filas aceptadas y rechazadas.', 1;
IF @TotalAceptado IS NULL OR @TotalRechazado IS NULL
   OR @TotalAceptado <> CONVERT(DECIMAL(38,4), 19088699.3794)
   OR @TotalRechazado <> CONVERT(DECIMAL(38,4), 346.3874)
    THROW 51302, 'Los importes no coinciden con los archivos originales.', 1;
-- Se amplía y conserva la escala explícita antes de sumar los acumulados.
SELECT @Aceptadas AS FilasAceptadas, @Rechazadas AS FilasRechazadas,
       @Aceptadas + @Rechazadas AS FilasConciliadas,
       @TotalAceptado AS TotalAceptado, @TotalRechazado AS TotalRechazado,
       CONVERT(DECIMAL(28,4), @TotalAceptado)
         + CONVERT(DECIMAL(28,4), @TotalRechazado) AS TotalConciliado,
       'CARGA CONCILIADA' AS Resultado;
/* ==================== FIN 06 ==================== */
GO

/* ==================== INICIO Evidencia 02 | Trazabilidad y Mapeo de Dependencias DDL ==================== */
USE [Pagos];
GO
-- La vista y los módulos se crean antes de consultar sus dependencias.
-- La escalar solo usa su parámetro y no depende de PAGOS.
SELECT DISTINCT SCHEMA_NAME(o.schema_id) AS Esquema,
       o.name AS ObjetoDependiente, o.type AS Tipo, o.type_desc AS DescripcionTipo,
       d.referenced_schema_name AS EsquemaReferenciado,
       d.referenced_entity_name AS TablaReferenciada,
       d.is_schema_bound_reference AS ReferenciaConBinding
FROM sys.sql_expression_dependencies AS d
INNER JOIN sys.objects AS o ON o.object_id = d.referencing_id
WHERE d.referenced_entity_name = N'PAGOS'
  AND d.referenced_id = OBJECT_ID(N'dbo.PAGOS')
  AND o.type IN ('V', 'FN', 'IF', 'TF', 'P') AND o.is_ms_shipped = 0
ORDER BY ObjetoDependiente;
/* ==================== FIN Evidencia 02 ==================== */
GO

/* ==================== INICIO Evidencia 03 | Auditoría de Fragmentación de Índices ==================== */
USE [Pagos];
GO
DECLARE @Objeto INT = OBJECT_ID(N'dbo.PAGOS');
IF @Objeto IS NULL THROW 51304, 'No existe dbo.PAGOS.', 1;

-- Primera medición: LIMITED, tal como indica la guía.
SELECT i.name AS Indice, ps.index_type_desc AS Tipo,
       ps.page_count AS Paginas,
       CONVERT(DECIMAL(7,2), ps.avg_fragmentation_in_percent) AS FragmentacionPorcentaje,
       CASE WHEN ps.avg_fragmentation_in_percent > 30 THEN 'REBUILD'
            WHEN ps.avg_fragmentation_in_percent >= 10 THEN 'REORGANIZE'
            ELSE 'SIN MANTENIMIENTO POR UMBRAL' END AS SugerenciaSegunGuia,
       CASE WHEN ps.page_count < 128 THEN 'Índice pequeño: evaluar utilidad antes de intervenir.'
            ELSE 'Evaluar también uso, carga, espacio y costo del mantenimiento.' END AS Observacion
FROM sys.dm_db_index_physical_stats(DB_ID(), @Objeto, NULL, NULL, 'LIMITED') AS ps
JOIN sys.indexes AS i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.index_id > 0 AND ps.index_level = 0 AND ps.alloc_unit_type_desc = 'IN_ROW_DATA'
ORDER BY ps.avg_fragmentation_in_percent DESC;

-- Complemento: LIMITED devuelve NULL para densidad. SAMPLED permite medirla;
-- SQL Server puede usar DETAILED automáticamente para índices pequeños.
SELECT i.name AS Indice, ps.page_count AS Paginas,
       CONVERT(DECIMAL(7,2), ps.avg_page_space_used_in_percent) AS DensidadPaginasPorcentaje,
       CONVERT(DECIMAL(7,2), ps.avg_fragment_size_in_pages) AS PromedioPaginasPorFragmento
FROM sys.dm_db_index_physical_stats(DB_ID(), @Objeto, NULL, NULL, 'SAMPLED') AS ps
JOIN sys.indexes AS i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.index_id > 0 AND ps.index_level = 0 AND ps.alloc_unit_type_desc = 'IN_ROW_DATA'
ORDER BY i.name;
/* ==================== FIN Evidencia 03 ==================== */
GO

/* ==================== INICIO Evidencia 04 | Medición de Capacidad y Espacio en Disco (MDF/LDF) ==================== */
USE [Pagos];
GO
-- size y SpaceUsed se expresan en páginas de 8 KB.
-- MB = páginas * 8 / 1024 = páginas / 128.
-- Espacio libre INTERNO del archivo, no espacio libre del disco de Windows.
SELECT DB_NAME() AS BaseDatos, df.name AS NombreLogico,
       df.type_desc AS TipoArchivo, df.physical_name AS Ruta,
       CONVERT(DECIMAL(18,2), df.size / 128.0) AS TamanoTotalMB,
       CONVERT(DECIMAL(18,2), FILEPROPERTY(df.name, 'SpaceUsed') / 128.0) AS UtilizadoMB,
       CONVERT(DECIMAL(18,2),
               (df.size - FILEPROPERTY(df.name, 'SpaceUsed')) / 128.0) AS LibreInternoMB
FROM sys.database_files AS df
WHERE df.type = 0;
/* ==================== FIN Evidencia 04 ==================== */
GO

/* ==================== INICIO Evidencia 07 | Función Escalar con Vinculación de Esquema ==================== */
USE [Pagos];
GO
DECLARE @Casos TABLE(Importe DECIMAL(18,4), Esperado VARCHAR(10));
INSERT @Casos VALUES (0, 'BAJO'), (9.9999, 'BAJO'), (10, 'MEDIO'),
                     (19.9999, 'MEDIO'), (20, 'ALTO'), (26.7889, 'ALTO'), (NULL, 'BAJO');
SELECT Importe, Esperado, dbo.ufn_ClasificarImportePago(Importe) AS Resultado,
       CASE WHEN dbo.ufn_ClasificarImportePago(Importe) = Esperado
            THEN 'CORRECTO' ELSE 'REVISAR' END AS Verificacion FROM @Casos;
IF EXISTS (SELECT 1 FROM @Casos WHERE dbo.ufn_ClasificarImportePago(Importe) <> Esperado)
    THROW 51303, 'La clasificación escalar no coincide con los umbrales.', 1;
SELECT TOP (10) MES, CTE, IMPORTEPAGO,
       dbo.ufn_ClasificarImportePago(IMPORTEPAGO) AS Clasificacion
FROM dbo.PAGOS ORDER BY MES, CTE, IMPORTEPAGO;
/* ==================== FIN Evidencia 07 ==================== */
GO

/* ==================== INICIO Evidencia 08 | Función de Tabla en Línea y CROSS APPLY ==================== */
USE [Pagos];
GO
SELECT f.FormaPago, COUNT_BIG(*) AS Registros, SUM(p.IMPORTEPAGO) AS TotalImporte,
       MIN(p.MES) AS PrimeraFecha, MAX(p.MES) AS UltimaFecha
FROM (VALUES (CONVERT(VARCHAR(30), 'DESCONOCIDO')),
             (CONVERT(VARCHAR(30), 'SUCURSAL')),
             (CONVERT(VARCHAR(30), 'DEBITO_AUT'))) AS f(FormaPago)
CROSS APPLY dbo.ufn_ObtenerPagosPorForma(f.FormaPago, '20260701', '20260930') AS p
GROUP BY f.FormaPago ORDER BY f.FormaPago;
SELECT TOP (10) p.*
FROM (VALUES (CONVERT(VARCHAR(30), 'DEBITO_AUT'))) AS f(FormaPago)
CROSS APPLY dbo.ufn_ObtenerPagosPorForma(f.FormaPago, '20260901', '20260930') AS p
ORDER BY p.MES, p.CTE, p.IMPORTEPAGO;
/* ==================== FIN Evidencia 08 ==================== */
GO

/* ==================== INICIO Evidencia 09 | Función Multisentencia de Resumen por Cliente ==================== */
USE [Pagos];
GO
DECLARE @Cliente VARCHAR(30) = (SELECT MIN(CTE) FROM dbo.PAGOS);
SELECT * FROM dbo.ufn_ResumenPagosCliente(@Cliente);
SELECT CTE, COUNT_BIG(*) AS CantidadDirecta, SUM(IMPORTEPAGO) AS TotalDirecto
FROM dbo.PAGOS WHERE CTE = @Cliente GROUP BY CTE;

IF @@TRANCOUNT <> 0 THROW 51304, 'Hay una transacción abierta.', 1;
IF EXISTS (SELECT 1 FROM dbo.PAGOS WHERE CTE LIKE 'PRUEBA[_]08[_]%')
    THROW 51305, 'Ya existen clientes reservados para esta prueba.', 1;
DECLARE @Filas INT;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_08_BAJO', 'CAJA', 'EFECTIVO', 5.0000, @Filas OUTPUT;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_08_MEDIO', 'CAJA', 'EFECTIVO', 15.0000, @Filas OUTPUT;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_08_ALTO', 'CAJA', 'EFECTIVO', 10.1234, @Filas OUTPUT;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_08_ALTO', 'CAJA', 'EFECTIVO', 20.0000, @Filas OUTPUT;
    SELECT r.* FROM (VALUES (CONVERT(VARCHAR(30), 'PRUEBA_08_BAJO')),
                           ('PRUEBA_08_MEDIO'), ('PRUEBA_08_ALTO'), ('PRUEBA_08_VACIO')) AS c(CTE)
    CROSS APPLY dbo.ufn_ResumenPagosCliente(c.CTE) AS r ORDER BY r.CTE;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT COUNT_BIG(*) AS PruebasRestantes FROM dbo.PAGOS WHERE CTE LIKE 'PRUEBA[_]08[_]%';
/* ==================== FIN Evidencia 09 ==================== */
GO

/* ==================== INICIO Evidencia 10 | Registro Transaccional con Parámetro OUTPUT ==================== */
USE [Pagos];
GO
IF @@TRANCOUNT <> 0 THROW 51304, 'Hay una transacción abierta.', 1;
IF EXISTS (SELECT 1 FROM dbo.PAGOS WHERE CTE IN ('PRUEBA_09A', '0000123'))
    THROW 51305, 'El código de prueba ya existe.', 1;
DECLARE @Filas INT;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_09A', 'CAJA', 'EFECTIVO', 125.6789, @Filas OUTPUT;
    IF @Filas <> 1 THROW 51306, 'Se esperaba una fila insertada.', 1;
    SELECT @Filas AS FilasInsertadasOUTPUT;
    EXEC dbo.usp_RegistrarPago '20261026', '0000123', 'CAJA', 'EFECTIVO', 10.1234, @Filas OUTPUT;
    SELECT * FROM dbo.PAGOS WHERE CTE IN ('PRUEBA_09A', '0000123') ORDER BY CTE;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT COUNT_BIG(*) AS PruebasRestantes, @@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.PAGOS WHERE CTE IN ('PRUEBA_09A', '0000123');
/* ==================== FIN Evidencia 10 ==================== */
GO

/* ==================== INICIO Evidencia 11 | Registro Transaccional con Parámetro OUTPUT ==================== */
USE [Pagos];
GO
IF @@TRANCOUNT <> 0 THROW 51304, 'Hay una transacción abierta.', 1;
DECLARE @Filas INT, @Capturado BIT = 0;
BEGIN TRY
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_09B', 'CAJA', 'EFECTIVO', -10.0000, @Filas OUTPUT;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51105 THROW;
    SET @Capturado = 1;
    SELECT ERROR_NUMBER() AS ErrorEsperado51105, ERROR_MESSAGE() AS Mensaje,
           @@TRANCOUNT AS TransaccionesAbiertas;
END CATCH;
IF @Capturado = 0 THROW 51307, 'No se rechazó el importe negativo.', 1;
/* ==================== FIN Evidencia 11 ==================== */
GO

/* ==================== INICIO Evidencia 12 | Registro Transaccional con Parámetro OUTPUT ==================== */
USE [Pagos];
GO
IF @@TRANCOUNT <> 0 THROW 51304, 'Hay una transacción abierta.', 1;
IF EXISTS (SELECT 1 FROM dbo.PAGOS WHERE CTE = 'PRUEBA_09C')
    THROW 51305, 'El código de prueba ya existe.', 1;
DECLARE @Filas INT, @Capturado BIT = 0;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_09C', 'CAJA', 'EFECTIVO', 12.3456, @Filas OUTPUT;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_09C', 'CAJA', 'EFECTIVO', 12.3456, @Filas OUTPUT;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51106 THROW;
    SET @Capturado = 1;
    SELECT ERROR_NUMBER() AS ErrorEsperado51106, ERROR_MESSAGE() AS Mensaje;
END CATCH;
IF @Capturado = 0 THROW 51308, 'No se rechazó la coincidencia exacta.', 1;
SELECT COUNT_BIG(*) AS PruebasRestantes, @@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.PAGOS WHERE CTE = 'PRUEBA_09C';
/* ==================== FIN Evidencia 12 ==================== */
GO

/* ==================== INICIO Evidencia 13 | Anulación Transaccional sin Campo de Estado ==================== */
USE [Pagos];
GO
IF @@TRANCOUNT <> 0 THROW 51304, 'Hay una transacción abierta.', 1;
IF EXISTS (SELECT 1 FROM dbo.PAGOS WHERE CTE = 'PRUEBA_10A')
    THROW 51305, 'El código de prueba ya existe.', 1;
DECLARE @Insertadas INT, @Eliminadas INT;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_10A', 'CAJA', 'EFECTIVO', 50.4321, @Insertadas OUTPUT;
    SELECT * FROM dbo.PAGOS WHERE CTE = 'PRUEBA_10A';
    EXEC dbo.usp_EliminarPagoLaboratorio '20261026', 'PRUEBA_10A', 'CAJA', 'EFECTIVO',
         50.4321, @Eliminadas OUTPUT;
    IF @Eliminadas <> 1 THROW 51309, 'Se esperaba una fila eliminada.', 1;
    SELECT @Insertadas AS InsertadasOUTPUT, @Eliminadas AS EliminadasOUTPUT,
           (SELECT COUNT_BIG(*) FROM dbo.PAGOS WHERE CTE = 'PRUEBA_10A') AS FilasTrasEliminar;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
SELECT COUNT_BIG(*) AS PruebasRestantes, @@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.PAGOS WHERE CTE = 'PRUEBA_10A';
/* ==================== FIN Evidencia 13 ==================== */
GO

/* ==================== INICIO Evidencia 14 | Anulación Transaccional sin Campo de Estado ==================== */
USE [Pagos];
GO
IF @@TRANCOUNT <> 0 THROW 51304, 'Hay una transacción abierta.', 1;
IF EXISTS (SELECT 1 FROM dbo.PAGOS WHERE CTE = 'PRUEBA_10B')
    THROW 51305, 'El código de prueba ya existe.', 1;
DECLARE @Filas INT, @Capturado BIT = 0;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.usp_RegistrarPago '20261026', 'PRUEBA_10B', 'CAJA', 'EFECTIVO', 21.0001, @Filas OUTPUT;
    EXEC dbo.usp_EliminarPagoLaboratorio '20261026', 'PRUEBA_10B', 'CAJA', 'EFECTIVO', 21.0001, @Filas OUTPUT;
    EXEC dbo.usp_EliminarPagoLaboratorio '20261026', 'PRUEBA_10B', 'CAJA', 'EFECTIVO', 21.0001, @Filas OUTPUT;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51203 THROW;
    SET @Capturado = 1;
    SELECT ERROR_NUMBER() AS ErrorEsperado51203, ERROR_MESSAGE() AS Mensaje;
END CATCH;
IF @Capturado = 0 THROW 51310, 'No se rechazó la segunda eliminación.', 1;
SELECT COUNT_BIG(*) AS PruebasRestantes, @@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.PAGOS WHERE CTE = 'PRUEBA_10B';
/* ==================== FIN Evidencia 14 ==================== */
GO

/* ==================== INICIO Evidencia 15 | Anulación Transaccional sin Campo de Estado ==================== */
USE [Pagos];
GO
IF @@TRANCOUNT <> 0 THROW 51304, 'Hay una transacción abierta.', 1;
IF EXISTS (SELECT 1 FROM dbo.PAGOS WHERE CTE = 'PRUEBA_10C')
    THROW 51305, 'El código de prueba ya existe.', 1;
DECLARE @Filas INT, @Capturado BIT = 0;
BEGIN TRY
    BEGIN TRANSACTION;
    -- Inserción directa intencional para comprobar el riesgo de duplicados.
    INSERT dbo.PAGOS(MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO)
    VALUES ('20261026', 'PRUEBA_10C', 'CAJA', 'EFECTIVO', 22.0000),
           ('20261026', 'PRUEBA_10C', 'CAJA', 'EFECTIVO', 22.0000);
    EXEC dbo.usp_EliminarPagoLaboratorio '20261026', 'PRUEBA_10C', 'CAJA', 'EFECTIVO', 22.0000, @Filas OUTPUT;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51204 THROW;
    SET @Capturado = 1;
    SELECT ERROR_NUMBER() AS ErrorEsperado51204, ERROR_MESSAGE() AS Mensaje;
END CATCH;
IF @Capturado = 0 THROW 51311, 'No se rechazó la identificación ambigua.', 1;
SELECT COUNT_BIG(*) AS PruebasRestantes, @@TRANCOUNT AS TransaccionesAbiertas
FROM dbo.PAGOS WHERE CTE = 'PRUEBA_10C';
/* ==================== FIN Evidencia 15 ==================== */
GO

/* ==================== INICIO Evidencia 17 | Auditoría de Metadatos de Objetos Programables ==================== */
USE [Pagos];
GO
SELECT SCHEMA_NAME(o.schema_id) AS Esquema, o.name AS Objeto,
       o.type AS Tipo, o.type_desc AS Descripcion,
       m.is_schema_bound AS SchemaBinding
FROM sys.objects AS o JOIN sys.sql_modules AS m ON m.object_id = o.object_id
WHERE o.is_ms_shipped = 0 AND o.schema_id = SCHEMA_ID(N'dbo')
  AND o.type IN ('FN', 'IF', 'TF', 'P', 'V') ORDER BY o.type, o.name;
SELECT o.name AS Objeto, o.type AS TipoObjeto, p.parameter_id AS Orden,
       CASE WHEN p.parameter_id = 0 THEN '(RETORNO ESCALAR)' ELSE p.name END AS Parametro,
       ty.name AS TipoDato, p.max_length AS LongitudBytes,
       p.[precision] AS [Precision], p.[scale] AS Escala,
       CASE WHEN p.parameter_id = 0 THEN 'RETORNO'
            WHEN p.is_output = 1 THEN 'OUTPUT' ELSE 'ENTRADA' END AS Direccion
FROM sys.objects AS o
JOIN sys.parameters AS p ON p.object_id = o.object_id
JOIN sys.types AS ty ON ty.user_type_id = p.user_type_id
WHERE o.is_ms_shipped = 0 AND o.schema_id = SCHEMA_ID(N'dbo')
  AND o.type IN ('FN', 'IF', 'TF', 'P') ORDER BY o.name, p.parameter_id;
SELECT type AS Tipo, COUNT(*) AS Cantidad FROM sys.objects
WHERE is_ms_shipped = 0 AND schema_id = SCHEMA_ID(N'dbo')
  AND type IN ('FN', 'IF', 'TF', 'P', 'V') GROUP BY type ORDER BY type;

IF (SELECT COUNT(*) FROM sys.objects WHERE is_ms_shipped = 0 AND schema_id = SCHEMA_ID(N'dbo')
    AND type IN ('FN', 'IF', 'TF', 'P')) <> 5
    THROW 51312, 'Se esperaban tres funciones y dos procedimientos.', 1;
IF (SELECT COUNT(*) FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.PAGOS')) <> 5
    THROW 51313, 'PAGOS debe conservar cinco columnas.', 1;
IF (SELECT COUNT(*) FROM sys.sql_modules AS m JOIN sys.objects AS o ON o.object_id = m.object_id
    WHERE o.schema_id = SCHEMA_ID(N'dbo') AND o.is_ms_shipped = 0
      AND o.type IN ('FN', 'IF', 'TF') AND m.is_schema_bound = 1) <> 3
    THROW 51314, 'Se esperaban tres funciones con SCHEMABINDING.', 1;
IF OBJECT_ID(N'dbo.vw_PagosDetalle', N'V') IS NULL
    THROW 51315, 'Falta la vista de laboratorio.', 1;
IF EXISTS (SELECT 1 FROM dbo.PAGOS WHERE CTE LIKE 'PRUEBA[_]%')
    THROW 51316, 'Quedan registros de prueba.', 1;
IF @@TRANCOUNT <> 0 THROW 51317, 'Hay una transacción abierta.', 1;
IF (SELECT COUNT_BIG(*) FROM dbo.PAGOS) <> 501591
   OR (SELECT SUM(IMPORTEPAGO) FROM dbo.PAGOS) <> CONVERT(DECIMAL(38,4), 19088699.3794)
   OR (SELECT COUNT_BIG(*) FROM dbo.PAGOS_RECHAZADOS) <> 9
    THROW 51318, 'Los datos finales no coinciden con la conciliación.', 1;
SELECT DB_NAME() AS BaseActiva,
       (SELECT COUNT(*) FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.PAGOS')) AS ColumnasPAGOS,
       COUNT_BIG(*) AS FilasAceptadas, SUM(IMPORTEPAGO) AS TotalAceptado,
       (SELECT COUNT_BIG(*) FROM dbo.PAGOS_RECHAZADOS) AS FilasRechazadas,
       @@TRANCOUNT AS TransaccionesAbiertas FROM dbo.PAGOS;
/* ==================== FIN Evidencia 17 ==================== */
GO
