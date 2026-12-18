/******************************************************************************************
*                                                                                        *
*                 PRÁCTICA: CONSULTAS A LA BASE DE DATOS NORTHWIND                        *
*                                                                                        *
*  Descripción:                                                                          *
*  El presente script contiene el desarrollo de diversas consultas SQL realizadas        *
*  sobre la base de datos Northwind, con el objetivo de aplicar y reforzar el uso        *
*  de la sentencia SELECT y sus diferentes cláusulas. Se incluyen consultas básicas,     *
*  ejercicios propuestos por el docente y consultas generadas por el estudiante,         *
*  abarcando filtros, agrupaciones, funciones de agregación y relaciones entre tablas.   *
*                                                                                        *
*  Estudiante: Rolando Enrique Mayorga Mena                                              *
*  Fecha de creación: 25 de marzo de 2026                                                *
*                                                                                        *
******************************************************************************************/

USE Northwind
GO

/************************************************************
*1. Se requiere conocer el nombre de la empresa cliente, el nombre completo del empleado que atendió
el pedido y la cantidad total de pedidos registrados, considerando únicamente los pedidos realizados
entre 1997 y 1998 y enviados a los países USA, UK y Germany. Los resultados deben agruparse por
cliente y empleado. 
************************************************************/

SELECT c.CompanyName,e.FirstName + ' ' + e.LastName AS Empleado, COUNT(o.OrderID) AS TotalPedidos
FROM Orders o
INNER JOIN Customers c ON o.CustomerID = c.CustomerID
INNER JOIN Employees e ON o.EmployeeID = e.EmployeeID
WHERE YEAR(o.OrderDate) BETWEEN 1997 AND 1998
  AND o.ShipCountry IN ('USA', 'UK', 'Germany')
GROUP BY c.CompanyName, e.FirstName, e.LastName;

/************************************************************
*2. Se solicita encontrar el nombre de la categoría, la cantidad de productos vendidos y el promedio del
precio unitario registrado en el detalle del pedido, considerando únicamente productos cuyo precio en
la tabla Products se encuentre entre 10 y 50. Incluya solo registros de productos pertenecientes a
categorías cuyos nombres comiencen con las letras B o C. Los resultados deben agruparse por
categoría. 
************************************************************/

SELECT 
    c.CategoryName,
    SUM(od.Quantity) AS TotalVendidos,
    AVG(od.UnitPrice) AS PromedioPrecio
FROM [Order Details] od
INNER JOIN Products p ON od.ProductID = p.ProductID
INNER JOIN Categories c ON p.CategoryID = c.CategoryID
WHERE p.UnitPrice BETWEEN 10 AND 50
  AND c.CategoryName LIKE '[BC]%'
GROUP BY c.CategoryName;

/************************************************************
* 3. Encuentre el nombre completo del empleado, el país de envío y la suma total del freight de los pedidos,
considerando únicamente pedidos realizados en los años 1997 y 1998 y enviados a Brasil, México y
Francia. Muestre además la cantidad total de pedidos asociados a cada empleado y país. Los
resultados deben agruparse por empleado y país de envío. 
************************************************************/

SELECT 
    e.FirstName + ' ' + e.LastName AS Empleado,
    o.ShipCountry,
    SUM(o.Freight) AS TotalFreight,
    COUNT(o.OrderID) AS TotalPedidos
FROM Orders o
INNER JOIN Employees e ON o.EmployeeID = e.EmployeeID
WHERE YEAR(o.OrderDate) IN (1997, 1998)
  AND o.ShipCountry IN ('Brazil', 'Mexico', 'France')
GROUP BY e.FirstName, e.LastName, o.ShipCountry;

/************************************************************
* 4. El equipo de mercadeo necesita identificar los productos que generan más ingresos en la compañía.
Mostrar el top 3 en base a la cantidad de unidades vendidas y el precio unitario por mes 
************************************************************/

SELECT TOP 3
    DATENAME(MONTH, o.OrderDate) AS Mes,
    p.ProductName,
    SUM(od.Quantity * od.UnitPrice) AS Ingresos
FROM [Order Details] od
INNER JOIN Orders o ON od.OrderID = o.OrderID
INNER JOIN Products p ON od.ProductID = p.ProductID
GROUP BY DATENAME(MONTH, o.OrderDate), p.ProductName
ORDER BY Ingresos DESC;                                                 

/************************************************************
* 5. Obtener los nombres y ciudades de los clientes ubicados en las capitales de moda: Londres, París o
Madrid, Recupere los datos donde el título de contacto contenga la palabra “Manager”. Evite utilizar el
uso excesivo del OR. 
************************************************************/

SELECT 
    CompanyName,
    City,
    ContactTitle
FROM Customers
WHERE City IN ('London', 'Paris', 'Madrid')
  AND ContactTitle LIKE '%Manager%';

/************************************************************
*6. El departamento de de RRHH requiere conocer a los 2 mejores vendedores de la compañía,
considerando a los dos empleados con más tiempo de contratación y que además han realizado la
mayor cantidad de ventas.
************************************************************/

SELECT TOP 2
    e.FirstName + ' ' + e.LastName AS Empleado,
    COUNT(o.OrderID) AS TotalVentas,
    e.HireDate
FROM Employees e
INNER JOIN Orders o ON e.EmployeeID = o.EmployeeID
GROUP BY e.EmployeeID, e.FirstName, e.LastName, e.HireDate
ORDER BY e.HireDate ASC, TotalVentas DESC;

/************************************************************
*7. El área de operaciones necesita conocer a los 2 transportistas más utilizados, considerando aquellos
que han gestionado el mayor número de envíos. 
************************************************************/

SELECT TOP 2
    s.CompanyName,
    COUNT(o.OrderID) AS TotalEnvios
FROM Orders o
INNER JOIN Shippers s ON o.ShipVia = s.ShipperID
GROUP BY s.CompanyName
ORDER BY TotalEnvios DESC;