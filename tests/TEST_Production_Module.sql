USE u_wtrybus;
GO
SET NOCOUNT ON;
PRINT '=============================================================';
PRINT '   UNIT TESTS: PRODUCTION MODULE';
PRINT '=============================================================';

BEGIN TRANSACTION; 

BEGIN TRY
    -- 1. SETUP DANYCH
    DECLARE @ProdID INT, @PartID INT, @EmpID INT;
    
    -- Pracownik
    INSERT INTO Employees (FirstName, LastName, Email, Phone, OccupationID, CityID, PostalCode, Street, BuildingNumber)
    VALUES ('Bob', 'Builder', 'bob@test.pl', '000', 1, 1, '00', 'St', '1');
    SET @EmpID = SCOPE_IDENTITY();

    -- Materiał i Część (Tworzymy "Nogę testową")
    INSERT INTO Parts (PartName, PartDescription, MaterialID, UnitPrice) VALUES ('Test Leg', 'Desc', 1, 10.00);
    SET @PartID = SCOPE_IDENTITY();
    
    -- Dajemy na stan 10 nóg
    INSERT INTO PartsMagazine (PartID, Quantity, ResupplyThreshold) VALUES (@PartID, 10, 5);

    -- Produkt (Stół = 4 nogi)
    INSERT INTO Products (ProductName, UnitPrice, Description, CategoryID, ProductionTime, LaborPrice) 
    VALUES ('Test Table', 200, 'Desc', 1, 2, 50);
    SET @ProdID = SCOPE_IDENTITY();

    -- Przepis
    INSERT INTO ProductRecipes (ProductID, PartID, Quantity) VALUES (@ProdID, @PartID, 4);

    PRINT 'SETUP: Created Product ID ' + CAST(@ProdID AS VARCHAR) + ' needing 4x Part ID ' + CAST(@PartID AS VARCHAR);

    -- 2. TEST KALKULATORÓW
    DECLARE @MatCost MONEY = dbo.f_CalculateMaterialCostOfProduct(@ProdID); -- 4 * 10 = 40
    IF @MatCost = 40.00 PRINT 'COST TEST 1 PASSED'; ELSE PRINT 'COST TEST 1 FAILED';

    DECLARE @TotalCost MONEY = dbo.f_CalculateProductionCostOfProduct(@ProdID); -- 40 + 50 (Labor) = 90
    IF @TotalCost = 90.00 PRINT 'COST TEST 2 PASSED'; ELSE PRINT 'COST TEST 2 FAILED';

    -- 3. TEST PROCESU
    -- A. Create Order (1 sztuka = potrzeba 4 nogi. Mamy 10. Jest OK.)
    DECLARE @OrderID INT;
    EXEC sp_CreateProductionOrder @ProductID = @ProdID, @Quantity = 1;
    SET @OrderID = IDENT_CURRENT('ProductionOrders');
    PRINT 'Created Order ID: ' + CAST(@OrderID AS VARCHAR);

    -- B. Start Production
    EXEC sp_StartProduction @ProductionOrderID = @OrderID, @EmployeeID = @EmpID;
    
    -- Sprawdzamy, czy zabrało części (miało 10, zabrało 4, ma być 6)
    DECLARE @PartsLeft INT; SELECT @PartsLeft = Quantity FROM PartsMagazine WHERE PartID = @PartID;
    IF @PartsLeft = 6 PRINT 'PARTS CONSUMED PASSED'; ELSE PRINT 'PARTS CONSUMED FAILED';

    -- Sprawdzamy czy pracownik jest zajęty
    IF dbo.f_IsEmployeeAvailable(@EmpID) = 0 PRINT 'EMPLOYEE BUSY STATUS PASSED'; ELSE PRINT 'EMPLOYEE BUSY STATUS FAILED';

    -- C. Complete Production
    EXEC sp_CompleteProduction @ProductionOrderID = @OrderID;

    -- Sprawdzamy czy przybył produkt (było 0, ma być 1)
    DECLARE @ProdStock INT; SELECT @ProdStock = Quantity FROM ProductsMagazine WHERE ProductID = @ProdID;
    IF @ProdStock = 1 PRINT 'PRODUCT STOCKUP PASSED'; ELSE PRINT 'PRODUCT STOCKUP FAILED';

    -- D. Test Blokady
    BEGIN TRY
        UPDATE ProductionOrders SET Quantity = 999 WHERE ProductionOrderID = @OrderID;
        PRINT 'LOCK FAILED';
    END TRY
    BEGIN CATCH
        PRINT 'LOCK PASSED (Error: ' + ERROR_MESSAGE() + ')';
    END CATCH

END TRY
BEGIN CATCH
    PRINT '❌ CRITICAL ERROR: ' + ERROR_MESSAGE();
END CATCH

ROLLBACK TRANSACTION; -- Cleanup
PRINT '=============================================================';