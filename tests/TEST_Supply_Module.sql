USE u_wtrybus;
GO
SET NOCOUNT ON;
PRINT '=============================================================';
PRINT '   UNIT TESTS: SUPPLY MODULE';
PRINT '=============================================================';

BEGIN TRANSACTION;

BEGIN TRY
    -- 1. SETUP
    DECLARE @SuppID INT, @PartID INT, @SupplyOrderID INT;

    -- Dostawca
    INSERT INTO Suppliers (SupplierName, Email, Phone, CityID, PostalCode, Street, BuildingNumber)
    VALUES ('Mega Parts Ltd', 'supply@test.com', '123', 1, '00', 'Ind', '1');
    SET @SuppID = SCOPE_IDENTITY();

    -- Część (Startujemy z zerowym stanem w magazynie, żeby sprawdzić czy INSERT zadziała)
    INSERT INTO Parts (PartName, PartDescription, MaterialID, UnitPrice) 
    VALUES ('Engine V8', 'Test', 1, 500.00);
    SET @PartID = SCOPE_IDENTITY();

    PRINT 'SETUP: Created Supplier ID ' + CAST(@SuppID AS VARCHAR) + ' and Part ID ' + CAST(@PartID AS VARCHAR);

    -- 2. TEST PROCESU
    
    -- A. Zamawiamy 10 silników
    DECLARE @Json NVARCHAR(MAX) = '[{"PartID": ' + CAST(@PartID AS VARCHAR) + ', "Quantity": 10}]';
    EXEC sp_OrderPartsFromSupplier @SupplierID = @SuppID, @PartsJSON = @Json;
    SET @SupplyOrderID = IDENT_CURRENT('PartsOrders');
    
    IF EXISTS(SELECT 1 FROM PartsOrders WHERE PartOrderID = @SupplyOrderID AND StatusID = 1)
        PRINT 'ORDER CREATED PASSED'; 
    ELSE 
        PRINT 'ORDER CREATED FAILED';

    -- B. Przyjmujemy dostawę
    EXEC sp_ReceivePartsDelivery @PartOrderID = @SupplyOrderID;

    -- C. Sprawdzamy stan magazynu (Powinno być 10, mimo że wcześniej rekordu nie było)
    DECLARE @Stock INT; SELECT @Stock = Quantity FROM PartsMagazine WHERE PartID = @PartID;
    
    IF @Stock = 10 
        PRINT 'RESTOCK (INSERT/UPDATE) PASSED'; 
    ELSE 
        PRINT 'RESTOCK FAILED (Stock: ' + ISNULL(CAST(@Stock AS VARCHAR), 'NULL') + ')';

    -- D. Sprawdzamy status
    IF EXISTS(SELECT 1 FROM PartsOrders WHERE PartOrderID = @SupplyOrderID AND CompletionDate IS NOT NULL)
        PRINT 'STATUS UPDATE PASSED';
    ELSE
        PRINT 'STATUS UPDATE FAILED';

    -- E. Test Blokady
    BEGIN TRY
        UPDATE PartsOrders SET SupplierID = 999 WHERE PartOrderID = @SupplyOrderID;
        PRINT 'LOCK FAILED';
    END TRY
    BEGIN CATCH
        PRINT 'LOCK PASSED (Error: ' + ERROR_MESSAGE() + ')';
    END CATCH

END TRY
BEGIN CATCH
    PRINT 'CRITICAL ERROR: ' + ERROR_MESSAGE();
END CATCH

ROLLBACK TRANSACTION;
PRINT '=============================================================';