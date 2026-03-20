-- Koszty jednostkowe produkcji wszystkich produktów:
CREATE VIEW ProductsUnitCosts AS
SELECT 
    p.ProductID,
    p.ProductName,
    p.CategoryID,
    p.laborPrice,
    p.laborPrice + ROUND(SUM(pr.Quantity * pa.UnitPrice), 2) AS UnitCost
FROM Products p
JOIN ProductRecipes pr ON p.ProductID = pr.ProductID
JOIN Parts pa ON pr.PartID = pa.PartID
GROUP BY 
    p.ProductID, 
    p.ProductName, 
    p.CategoryID, 
    p.laborPrice;
GO

--Części z których składają się produkty
CREATE VIEW ProductRecipeInformation AS
SELECT
p.ProductID,
p.ProductName,
pa.partID,
pa.PartName,
pr.Quantity
FROM Products p
JOIN ProductRecipes pr ON p.ProductID = pr.ProductID
JOIN Parts pa ON pr.PartID = pa.PartID;
GO

--Koszty jednostkowe produkcji według tygodnia:
CREATE VIEW WeeklyProductCost AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    DATEPART(WEEK, po.CreatedDate) AS Week,
    c.CategoryName,
    p.ProductName,
    ROUND(SUM(po.Quantity * vc.UnitCost), 2) AS TotalCost
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
JOIN ProductsUnitCosts vc ON vc.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate), 
    DATEPART(WEEK, po.CreatedDate), 
    c.CategoryName, 
    p.ProductName;
GO

--Koszty jednostkowe produkcji według miesiąca:
CREATE VIEW MonthlyProductCosts AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    MONTH(po.CreatedDate) AS Month,
    c.CategoryName,
    p.ProductName,
    ROUND(SUM(po.Quantity * vc.UnitCost), 2) AS TotalCost
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
JOIN ProductsUnitCosts vc ON vc.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate), 
    MONTH(po.CreatedDate), 
    c.CategoryName, 
    p.ProductName;
GO

--Koszty jednostkowe produkcji według kwartału:
CREATE VIEW QuarterlyProductCosts AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    DATEPART(QUARTER, po.CreatedDate) AS Quarter,
    c.CategoryName,
    p.ProductName,
    ROUND(SUM(po.Quantity * vc.UnitCost), 2) AS TotalCost
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
JOIN ProductsUnitCosts vc ON vc.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate), 
    DATEPART(QUARTER, po.CreatedDate), 
    c.CategoryName, 
    p.ProductName;
GO

--Koszty jednostkowe produkcji według roku:
CREATE VIEW YearlyProductCosts AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    c.CategoryName,
    p.ProductName,
    ROUND(SUM(po.Quantity * vc.UnitCost), 2) AS TotalCost
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
JOIN ProductsUnitCosts vc ON vc.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate), 
    c.CategoryName, 
    p.ProductName;
GO

--Koszty produkcji kategorii według tygodnia:
CREATE VIEW WeeklyCategoryCosts AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    DATEPART(WEEK, po.CreatedDate) AS Month,
    c.CategoryID,
    c.CategoryName,
    ROUND(SUM(po.Quantity * vc.UnitCost), 2) AS TotalCategoryCost
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
JOIN ProductsUnitCosts vc ON vc.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate),
    DATEPART(WEEK, po.CreatedDate),
    c.CategoryID,
    c.CategoryName;
GO

--Koszty produkcji kategorii według miesiąca:
CREATE VIEW MonthlyCategoryCosts AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    MONTH(po.CreatedDate) AS Month,
    c.CategoryName,
    ROUND(SUM(po.Quantity * vc.UnitCost), 2) AS TotalCategoryCost
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
JOIN ProductsUnitCosts vc ON vc.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate),
    MONTH(po.CreatedDate),
    c.CategoryName;
GO

--Koszty produkcji kategorii według kwartału:
CREATE VIEW QuarterlyCategoryCosts AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    DATEPART(QUARTER, po.CreatedDate) AS Quarter,
    c.CategoryID,
    c.CategoryName,
    ROUND(SUM(po.Quantity * vc.UnitCost), 2) AS TotalCategoryCost
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
JOIN ProductsUnitCosts vc ON vc.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate),
    DATEPART(QUARTER, po.CreatedDate),
    c.CategoryID,
    c.CategoryName;
GO

--Koszty produkcji kategorii według roku:
CREATE VIEW YearlyCategoryCost AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    c.CategoryID,
    c.CategoryName,
    ROUND(SUM(po.Quantity * vc.UnitCost), 2) AS TotalCategoryCost
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
JOIN ProductsUnitCosts vc ON vc.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate),
    c.CategoryID,
    c.CategoryName;
GO

--Produkty i ich ilości w magazynie oraz czy trzeba dorobić
CREATE VIEW ProductStock AS
SELECT 
    pm.ProductID,
    p.ProductName,
    pm.Quantity AS CurrentStock,
    pm.ResupplyThreshold,
    CASE 
        WHEN pm.Quantity < pm.ResupplyThreshold THEN 'Yes'
        ELSE 'No'
    END AS NeedsResupply
FROM ProductsMagazine pm
JOIN Products p ON pm.ProductID = p.ProductID;
GO

--Produkty zaplanowane do produkcji:
CREATE VIEW PlannedProduction AS
SELECT 
    po.ProductionOrderID,
    po.ProductID,
    p.ProductName,
    po.Quantity,
    po.CreatedDate
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
WHERE po.BeginningDate IS NULL;
GO

--Pełne informacje na temat klientów:
CREATE VIEW CustomerDetails AS
SELECT 
    c.CustomerID,
    ic.FirstName + ' ' + ic.LastName AS CustomerName,
    c.Email,
    c.Phone,
    ci.CityName,
    c.PostalCode,
    c.Street,
    c.BuildingNumber,
    NULL AS NIP
FROM Customers c
JOIN IndividualCustomers ic ON c.CustomerID = ic.CustomerID
JOIN Cities ci ON c.CityID = ci.CityID

UNION ALL

SELECT 
    c.CustomerID,
    cc.CompanyName AS CustomerName,
    c.Email,
    c.Phone,
    ci.CityName,
    c.PostalCode,
    c.Street,
    c.BuildingNumber,
    cc.NIP
FROM Customers c
JOIN CompanyCustomers cc ON c.CustomerID = cc.CustomerID
JOIN Cities ci ON c.CityID = ci.CityID;
GO

--Wszystkie szczegóły zamówień klientów
CREATE VIEW ClientProductOrderHistory AS
 SELECT
 o.OrderID,
 o.OrderDate,
 cd.CustomerID,
 cd.CustomerName,
 cd.NIP,
 cd.CityName,
 cd.Email,
 cd.Phone,
 od.ProductID,
 p.ProductName,
 od.Quantity,
 od.UnitPrice,
 od.DiscountPercentage,
 (od.UnitPrice * od.Quantity) AS ValueWithoutDiscount,
 (od.UnitPrice * od.Quantity * (1 - od.DiscountPercentage / 100.0)) AS ValueWithDiscount
 FROM Orders o
 JOIN OrderDetails od ON o.OrderID = od.OrderID
 JOIN Products p ON od.ProductID = p.ProductID
 JOIN CustomerDetails cd ON cd.CustomerID = o.CustomerID;
GO

--Historia zamówień klientów:
CREATE VIEW ClientOrderHistory AS
 SELECT
 ol.OrderID,
 ol.OrderDate,
 ol.CustomerID,
 ol.CustomerName,
 ol.NIP,
 ol.CityName,
 SUM(ol.ValueWithoutDiscount) AS ValueWithoutDiscounts,
 SUM(ol.ValueWithDiscount) AS ValueWithDiscounts,
 SUM(ol.ValueWithoutDiscount - ol.ValueWithDiscount) AS TotalDiscount,
 SUM(ol.Quantity) AS TotalQuantity
 FROM ClientProductOrderHistory ol
 GROUP BY
 ol.OrderID,
 ol.OrderDate,
 ol.CustomerID,
 ol.CustomerName,
 ol.NIP,
 ol.CityName;
GO

--Tygodniowa sprzedaż kategorii:
CREATE VIEW WeeklyCategorySales AS
SELECT 
    YEAR(o.OrderDate) AS Year,
    DATEPART(WEEK, o.OrderDate) AS Week,
    c.CategoryID,
    c.CategoryName,
    ROUND(SUM(od.Quantity * od.UnitPrice * (1 - od.DiscountPercentage / 100.0)), 2) AS SalesValue,
    SUM(od.Quantity) AS TotalQuantity
FROM Orders o
JOIN OrderDetails od ON o.OrderID = od.OrderID
JOIN Products p ON od.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
GROUP BY 
    YEAR(o.OrderDate),
    DATEPART(WEEK, o.OrderDate),
    c.CategoryID,
    c.CategoryName;
GO

--Miesięczna sprzedaż kategorii:
CREATE VIEW MonthlyCategorySales AS
SELECT 
    YEAR(o.OrderDate) AS Year,
    MONTH(o.OrderDate) AS Month,
    c.CategoryID,
    c.CategoryName,
    ROUND(SUM(od.Quantity * od.UnitPrice * (1 - od.DiscountPercentage / 100.0)), 2) AS SalesValue,
    SUM(od.Quantity) AS TotalQuantity
FROM Orders o
JOIN OrderDetails od ON o.OrderID = od.OrderID
JOIN Products p ON od.ProductID = p.ProductID
JOIN Categories c ON p.CategoryID = c.CategoryID
GROUP BY 
    YEAR(o.OrderDate),
    MONTH(o.OrderDate),
    c.CategoryID,
    c.CategoryName;
GO

--Plany produkcji produktów:
CREATE VIEW ProductionPlans AS
SELECT 
    po.ProductionOrderID,
    po.ProductID,
    p.ProductName,
    p.CategoryID,
    po.Quantity,
    po.CreatedDate,
    po.BeginningDate,
    po.CompletionDate,
    CASE 
        WHEN po.BeginningDate IS NULL THEN 'Planned'
        WHEN po.BeginningDate IS NOT NULL AND po.CompletionDate IS NULL THEN 'In progress'
        ELSE 'Completed'
    END AS ProductionStatus
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID;
GO

--Plany produkcji według tygodni:
CREATE VIEW WeeklyProductionPlans AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    DATEPART(WEEK, po.CreatedDate) AS Week,
    p.ProductID,
    p.ProductName,
    SUM(po.Quantity) AS PlannedQuantity
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate),
    DATEPART(WEEK, po.CreatedDate),
    p.ProductID,
    p.ProductName;
GO

--Plany produkcji według miesięcy:
CREATE VIEW MonthlyProductionPlans AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    MONTH(po.CreatedDate) AS Month,
    p.ProductID,
    p.ProductName,
    SUM(po.Quantity) AS PlannedQuantity
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate),
    MONTH(po.CreatedDate),
    p.ProductID,
    p.ProductName;
GO

--Plany produkcji według lat:
CREATE VIEW YearlyProductionPlans AS
SELECT 
    YEAR(po.CreatedDate) AS Year,
    p.ProductID,
    p.ProductName,
    SUM(po.Quantity) AS PlannedQuantity
FROM ProductionOrders po
JOIN Products p ON po.ProductID = p.ProductID
GROUP BY 
    YEAR(po.CreatedDate),
    p.ProductID,
    p.ProductName;
GO
