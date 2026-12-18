-- S14 | Práctica de particionamiento de tablas en SQL Server
-- Ejecutar en SSMS en el orden indicado, empezando con una instancia
-- donde todavía no exista la base de datos PracticaParticionamiento.

-- 1. Crear la base de datos
-- Crea la base de datos de la práctica y selecciona su contexto para ejecutar los pasos
-- siguientes.
CREATE DATABASE PracticaParticionamiento;
GO

USE [PracticaParticionamiento];
GO

-- 2. Crear la tabla PAGOS
-- Define la tabla de pagos individuales. IdPago es la clave primaria y se genera con
-- IDENTITY. MES almacena la fecha de cada pago e IMPORTEPAGO conserva cuatro decimales.
CREATE TABLE dbo.PAGOS
(
    IdPago INT IDENTITY(1,1) PRIMARY KEY,
    MES DATE NOT NULL,
    CTE VARCHAR(20) NOT NULL,
    TIPO_DOC VARCHAR(30) NOT NULL,
    FORMA_P VARCHAR(30) NOT NULL,
    IMPORTEPAGO DECIMAL(18,4) NOT NULL
);
GO

-- 3. Insertar datos de prueba en PAGOS
-- Carga los diez pagos de prueba de enero a abril de 2026 con sus fechas, clientes, tipos de
-- documento, formas de pago e importes.
INSERT INTO dbo.PAGOS
    (MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO)
VALUES
('2026-01-05', 'C001', 'FACTURA', 'EFECTIVO', 1500),
('2026-01-10', 'C002', 'FACTURA', 'TARJETA CREDITO', 2500),
('2026-01-15', 'C003', 'RECIBO', 'EFECTIVO', 1000),
('2026-02-03', 'C004', 'FACTURA', 'TRANSFERENCIA', 3000),
('2026-02-12', 'C005', 'RECIBO', 'TARJETA DEBITO', 1800),
('2026-02-20', 'C006', 'FACTURA', 'EFECTIVO', 1200),
('2026-03-02', 'C007', 'FACTURA', 'TARJETA CREDITO', 4000),
('2026-03-11', 'C008', 'RECIBO', 'EFECTIVO', 2200),
('2026-03-25', 'C009', 'FACTURA', 'TRANSFERENCIA', 3500),
('2026-04-08', 'C010', 'FACTURA', 'EFECTIVO', 1700);
GO

-- 4. Consultar los datos originales
-- Lista los diez pagos originales en orden cronológico por MES.
SELECT *
FROM dbo.PAGOS
ORDER BY MES;
GO

-- 5. Consultar el resumen de pagos por mes
-- Agrupa por año y mes. DATEFROMPARTS construye el primer día de cada mes, COUNT cuenta los
-- pagos y SUM acumula el importe.
SELECT
    DATEFROMPARTS(YEAR(MES), MONTH(MES), 1) AS MesInicio,
    COUNT(*) AS CantidadPagos,
    SUM(IMPORTEPAGO) AS MontoPagado
FROM dbo.PAGOS
GROUP BY
    YEAR(MES),
    MONTH(MES)
ORDER BY MesInicio;
GO

-- 6. Crear la función de particionamiento mensual
-- Define cuatro particiones con los límites del 1 de febrero, 1 de marzo y 1 de abril de
-- 2026. Con RANGE RIGHT, el valor de cada límite entra en la partición de la derecha.
CREATE PARTITION FUNCTION PF_PagosMensuales (DATE)
AS RANGE RIGHT FOR VALUES
(
    '2026-02-01',
    '2026-03-01',
    '2026-04-01'
);
GO

-- 7. Crear el esquema de particionamiento
-- Vincula el esquema PS_PagosMensuales a la función PF_PagosMensuales y asigna todas sus
-- particiones al grupo de archivos PRIMARY.
CREATE PARTITION SCHEME PS_PagosMensuales
AS PARTITION PF_PagosMensuales
ALL TO ([PRIMARY]);
GO

-- 8. Crear la tabla particionada
-- Crea la tabla de resumen. MesInicio es la clave primaria agrupada y determina la partición
-- donde se almacena cada fila.
CREATE TABLE dbo.PagosMensuales
(
    MesInicio DATE NOT NULL,
    CantidadPagos INT NOT NULL,
    MontoPagado DECIMAL(18,4) NOT NULL,

    CONSTRAINT PK_PagosMensuales
        PRIMARY KEY CLUSTERED (MesInicio)
)
ON PS_PagosMensuales(MesInicio);
GO

-- 9. Insertar el resumen mensual en la tabla particionada
-- Consolida los pagos de dbo.PAGOS por año y mes. Inserta cuatro filas de resumen, una por
-- cada mes del conjunto inicial.
INSERT INTO dbo.PagosMensuales
(
    MesInicio,
    CantidadPagos,
    MontoPagado
)
SELECT
    DATEFROMPARTS(YEAR(MES), MONTH(MES), 1),
    COUNT(*),
    SUM(IMPORTEPAGO)
FROM dbo.PAGOS
GROUP BY
    YEAR(MES),
    MONTH(MES);
GO

-- 10. Consultar la tabla particionada
-- Consulta los cuatro resúmenes iniciales en orden cronológico.
SELECT *
FROM dbo.PagosMensuales
ORDER BY MesInicio;
GO

-- 11. Actualizar o insertar los registros mensuales
-- Recalcula los meses existentes con UPDATE e incorpora los faltantes con INSERT y NOT
-- EXISTS. En la carga inicial, se actualizan cuatro filas y se insertan cero.
-- Recalcular el resumen mensual y actualizar los meses existentes.
UPDATE destino
SET
    destino.CantidadPagos = origen.CantidadPagos,
    destino.MontoPagado = origen.MontoPagado
FROM dbo.PagosMensuales AS destino
INNER JOIN
(
    SELECT
        DATEFROMPARTS(YEAR(MES), MONTH(MES), 1) AS MesInicio,
        COUNT(*) AS CantidadPagos,
        SUM(IMPORTEPAGO) AS MontoPagado
    FROM dbo.PAGOS
    GROUP BY YEAR(MES), MONTH(MES)
) AS origen
ON destino.MesInicio = origen.MesInicio;

-- Insertar únicamente los meses que todavía no existen en el destino.
INSERT INTO dbo.PagosMensuales
    (MesInicio, CantidadPagos, MontoPagado)
SELECT
    origen.MesInicio,
    origen.CantidadPagos,
    origen.MontoPagado
FROM
(
    SELECT
        DATEFROMPARTS(YEAR(MES), MONTH(MES), 1) AS MesInicio,
        COUNT(*) AS CantidadPagos,
        SUM(IMPORTEPAGO) AS MontoPagado
    FROM dbo.PAGOS
    GROUP BY YEAR(MES), MONTH(MES)
) AS origen
WHERE NOT EXISTS
(
    SELECT 1
    FROM dbo.PagosMensuales AS destino
    WHERE destino.MesInicio = origen.MesInicio
);
GO

-- 12. Identificar a qué partición pertenece cada mes
-- Usa $PARTITION para mostrar el número de partición de cada fila. Enero, febrero, marzo y
-- abril aparecen en las particiones 1, 2, 3 y 4, respectivamente.
SELECT
    MesInicio,
    CantidadPagos,
    MontoPagado,
    $PARTITION.PF_PagosMensuales(MesInicio) AS NumeroParticion
FROM dbo.PagosMensuales
ORDER BY MesInicio;
GO

-- 13. Consultar una partición específica
-- Filtra por la partición 2. El resultado corresponde a febrero de 2026, con 3 pagos por
-- 6.000.
SELECT *
FROM dbo.PagosMensuales
WHERE $PARTITION.PF_PagosMensuales(MesInicio) = 2;
GO

-- 14. Consultar los registros de un mes específico
-- Filtra desde el 1 de febrero inclusive hasta el 1 de marzo exclusivo. Devuelve una fila
-- con 3 pagos por 6.000.
SELECT *
FROM dbo.PagosMensuales
WHERE MesInicio >= '2026-02-01'
  AND MesInicio < '2026-03-01';
GO

-- 15. Comprobar que no existan meses duplicados
-- Agrupa por MesInicio y devuelve los meses que tendrían más de una fila. La cuadrícula
-- vacía confirma que no hay duplicados.
SELECT
    MesInicio,
    COUNT(*) AS CantidadRegistros
FROM dbo.PagosMensuales
GROUP BY MesInicio
HAVING COUNT(*) > 1;
GO

-- 16. Comprobar que los totales coincidan
-- Compara la cantidad de pagos y el importe total en ambas tablas. La carga inicial suma 10
-- pagos por 22.400 en cada una.
SELECT
    (SELECT COUNT(*)
     FROM dbo.PAGOS) AS TotalPagosOriginales,

    (SELECT SUM(IMPORTEPAGO)
     FROM dbo.PAGOS) AS MontoOriginal,

    (SELECT SUM(CantidadPagos)
     FROM dbo.PagosMensuales) AS TotalPagosResumen,

    (SELECT SUM(MontoPagado)
     FROM dbo.PagosMensuales) AS MontoResumen;
GO

-- 17. Realizar una prueba de actualización
-- Registra el pago de 2.000 del cliente C011 y vuelve a consultar el resumen antes de
-- sincronizarlo. En este punto, enero todavía muestra 3 pagos por 5.000.
INSERT INTO dbo.PAGOS
    (MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO)
VALUES
    ('2026-01-20', 'C011', 'FACTURA', 'EFECTIVO', 2000);

-- Consultar el resumen antes de volver a ejecutar el paso 11.
SELECT *
FROM dbo.PagosMensuales
ORDER BY MesInicio;
GO

-- 18. Realizar una prueba de inserción de un nuevo mes
-- Registra los dos pagos de mayo y ejecuta nuevamente el bloque del paso 11 antes de
-- consultar el resumen. Enero pasa a 4 pagos por 7.000 y mayo aparece con 2 pagos por 4.000.
INSERT INTO dbo.PAGOS
    (MES, CTE, TIPO_DOC, FORMA_P, IMPORTEPAGO)
VALUES
('2026-05-05', 'C012', 'FACTURA', 'TARJETA CREDITO', 2500),
('2026-05-15', 'C013', 'RECIBO', 'EFECTIVO', 1500);

-- Repetir el UPDATE y el INSERT del paso 11 con todos los pagos registrados.
-- Actualizar los meses existentes
UPDATE destino
SET
    destino.CantidadPagos = origen.CantidadPagos,
    destino.MontoPagado = origen.MontoPagado
FROM dbo.PagosMensuales AS destino
INNER JOIN
(
    SELECT
        DATEFROMPARTS(YEAR(MES), MONTH(MES), 1) AS MesInicio,
        COUNT(*) AS CantidadPagos,
        SUM(IMPORTEPAGO) AS MontoPagado
    FROM dbo.PAGOS
    GROUP BY YEAR(MES), MONTH(MES)
) AS origen
ON destino.MesInicio = origen.MesInicio;

-- Insertar los meses que todavía no existen
INSERT INTO dbo.PagosMensuales
    (MesInicio, CantidadPagos, MontoPagado)
SELECT
    origen.MesInicio,
    origen.CantidadPagos,
    origen.MontoPagado
FROM
(
    SELECT
        DATEFROMPARTS(YEAR(MES), MONTH(MES), 1) AS MesInicio,
        COUNT(*) AS CantidadPagos,
        SUM(IMPORTEPAGO) AS MontoPagado
    FROM dbo.PAGOS
    GROUP BY YEAR(MES), MONTH(MES)
) AS origen
WHERE NOT EXISTS
(
    SELECT 1
    FROM dbo.PagosMensuales AS destino
    WHERE destino.MesInicio = origen.MesInicio
);

-- Consultar el resumen ya actualizado.
SELECT *
FROM dbo.PagosMensuales
ORDER BY MesInicio;
GO

-- 19. Verificar la distribución de las particiones
-- Cuenta las filas del resumen en cada partición. Las particiones 1, 2 y 3 contienen una
-- fila cada una. La partición 4 contiene las filas de abril y mayo.
SELECT
    $PARTITION.PF_PagosMensuales(MesInicio) AS NumeroParticion,
    COUNT(*) AS CantidadRegistros
FROM dbo.PagosMensuales
GROUP BY
    $PARTITION.PF_PagosMensuales(MesInicio)
ORDER BY NumeroParticion;
GO
