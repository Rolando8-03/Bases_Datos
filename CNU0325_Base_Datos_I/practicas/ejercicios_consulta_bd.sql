/*
La base de datos Northwind contiene información de una empresa ficticia de importación y exportación: 
clientes, empleados, pedidos, productos, proveedores, etc. El objetivo es aprender de forma progresiva la 
sentencia SELECT y sus cláusulas. 
*/

/******************************************************************************************
*                                                                                        *
*                          CONSULTAS - BASE DE DATOS NORTHWIND                           *
*                                                                                        *
*                          Desarrollado por: Rolando Enrique Mayorga Mena                *
*                          Fecha: 20 de marzo de 2026                                    *
*                                                                                        *
******************************************************************************************/

USE NORTHWIND
GO

/************************************************************
*                                                          *
*               >>> CONSULTAS REALIZADAS <<<               *
*                                                          *
************************************************************/

--Listar el nombre de todos los productos
SELECT ProductName
FROM Products

--Mostrar el nombre y el precio unitario de los productos
SELECT ProductName, UnitPrice
FROM Products

--Obtener productos cuyo precio unitario sea mayor a 50
SELECT ProductName, UnitPrice
FROM Products
WHERE UnitPrice > 50

-- Listar productos que cuesten más de 50 y tengan en stock más de 20 unidades
SELECT ProductName, UnitPrice, UnitsInStock 
FROM Products 
WHERE UnitPrice > 50 AND UnitsInStock > 20

--Mostrar el precio unitario, el descuento del 10% y el precio con descuento
SELECT ProductName, UnitPrice, UnitPrice * 0.10 AS Descuento, UnitPrice - (UnitPrice * 0.10) AS PrecioConDescuento 
FROM Products

--Mostrar los productos con precio entre 20 y 30
SELECT ProductName, UnitPrice 
FROM Products 
WHERE UnitPrice BETWEEN 20 AND 30; 

--Mostrar productos de las categorías 1, 3 y 5
SELECT ProductName, CategoryID 
FROM Products 
WHERE CategoryID IN (1, 3, 5)

-- Listar clientes cuyo nombre de compañía empiece con “A”
SELECT CompanyName, ContactName 
FROM Customers 
WHERE CompanyName LIKE 'A%'; 

--Listar empleados ordenados por apellido ascendente
SELECT LastName, FirstName, Title 
FROM Employees 
ORDER BY LastName ASC

--Mostrar la cantidad de productos por categoría
SELECT CategoryID, COUNT(*) AS TotalProductos 
FROM Products 
GROUP BY CategoryID

--Mostrar las categorías que tienen más de 10 productos
SELECT CategoryID, COUNT(*) AS TotalProductos 
FROM Products 
GROUP BY CategoryID 
HAVING COUNT(*) > 10

--Mostrar pedidos con el nombre del cliente y el empleado que lo atendió

-- INNER JOIN 
SELECT Orders.OrderID, Customers.CompanyName, Employees.LastName 
FROM Orders  
INNER JOIN Customers ON Orders.CustomerID = Customers.CustomerID 
INNER JOIN Employees ON Orders.EmployeeID = Employees.EmployeeID; 

-- LEFT JOIN (todos los clientes aunque no tengan pedidos) 
SELECT Customers.CompanyName, Orders.OrderID 
FROM Customers 
LEFT JOIN Orders ON Customers.CustomerID = Orders.CustomerID; 

-- RIGHT JOIN (todos los pedidos, aunque falte el cliente) 
SELECT Customers.CompanyName, Orders.OrderID 
FROM Customers 
RIGHT JOIN Orders ON Customers.CustomerID = Orders.CustomerID; 

/************************************************************
*                                                          *
*               >>> CONSULTAS PROPUESTAS <<<               *
*                                                          *
************************************************************/

-- 1. Listar los productos cuyo stock sea menor a 10 unidades y ordenarlos por precio de mayor a menor.
SELECT ProductID, ProductName, UnitPrice, UnitsInStock
FROM Products
WHERE UnitsInStock < 10
ORDER BY UnitPrice DESC;

-- 2. Mostrar el nombre de los clientes que sean de México, España o Argentina.
SELECT CustomerID, ContactName, Country
FROM Customers
WHERE Country IN ('Argentina', 'Spain', 'Mexico');

-- 3. Listar los pedidos hechos en 1997, mostrando el ID de pedido y la fecha.
SELECT OrderID, OrderDate
FROM Orders
WHERE YEAR(OrderDate) = 1997;

-- 4. Obtener la cantidad total de pedidos por cliente y mostrar solo aquellos con más de 20 pedidos.
SELECT CustomerID, COUNT(OrderID) AS TotalPedidos
FROM Orders
GROUP BY CustomerID
HAVING COUNT(OrderID) > 20;

-- 5. Mostrar el nombre de cada producto junto al nombre de su categoría.
SELECT p.ProductName, c.CategoryName
FROM Products p
INNER JOIN Categories c 
ON p.CategoryID = c.CategoryID;

-- 6. Mostrar todos los empleados y, si tienen pedidos asignados, el número de pedidos.
SELECT e.EmployeeID, e.FirstName, COUNT(o.OrderID) AS TotalPedidos
FROM Employees e
LEFT JOIN Orders o 
ON e.EmployeeID = o.EmployeeID
GROUP BY e.EmployeeID, e.FirstName;

-- 7. Mostrar el nombre y precio de los productos más caros de cada categoría.
SELECT ProductName, UnitPrice, CategoryID
FROM Products p
WHERE UnitPrice = (
    SELECT MAX(UnitPrice)
    FROM Products
    WHERE CategoryID = p.CategoryID);

-- 8. Mostrar el nombre de los clientes y la fecha de sus pedidos realizados entre el 1 de enero de 1997 y el 31 de diciembre de 1997.
SELECT c.ContactName, o.OrderDate
FROM Orders o
INNER JOIN Customers c 
ON o.CustomerID = c.CustomerID
WHERE o.OrderDate BETWEEN '1997-01-01' AND '1997-12-31';

/************************************************************
*                                                          *
*                >>> CONSULTAS GENERADAS <<<               *
*                                                          *
************************************************************/

--1. Clientes que más dinero han generado
SELECT Customers.CompanyName, SUM([Order Details].UnitPrice *  [Order Details].Quantity) AS TotalGastado
FROM Customers 
INNER JOIN Orders 
    ON Customers.CustomerID = Orders.CustomerID
INNER JOIN [Order Details]  
    ON [Order Details].OrderID = [Order Details].OrderID
GROUP BY Customers.CompanyName
ORDER BY TotalGastado DESC;

--2. Productos que nunca se han vendido
SELECT p.ProductName, COUNT(od.ProductID) AS VecesVendido
FROM Products p
LEFT JOIN [Order Details] od 
    ON p.ProductID = od.ProductID
GROUP BY p.ProductName
ORDER BY VecesVendido ASC;

--3. Empleado con la mayor cantidad de pedidos atendidos
SELECT TOP 1 e.FirstName, e.LastName, COUNT(o.OrderID) AS TotalPedidos
FROM Employees e
INNER JOIN Orders o 
ON e.EmployeeID = o.EmployeeID
GROUP BY e.FirstName, e.LastName
ORDER BY TotalPedidos DESC;