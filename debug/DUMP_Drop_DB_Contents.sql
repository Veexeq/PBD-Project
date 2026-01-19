/*
    DELETE ALL DDL INCLUDING VIEWS
*/

USE u_wtrybus;
GO

PRINT '--- ROZPOCZYNAM CZYSZCZENIE BAZY ---';

-- 1. Usuwanie Kluczy Obcych (Foreign Keys)
-- Musimy je usunąć najpierw, żeby móc usunąć tabele
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'ALTER TABLE ' + QUOTENAME(OBJECT_SCHEMA_NAME(parent_object_id))
    + '.' + QUOTENAME(OBJECT_NAME(parent_object_id)) 
    + N' DROP CONSTRAINT ' + QUOTENAME(name) + N'; '
FROM sys.foreign_keys;
EXEC sp_executesql @sql;
PRINT 'Klucze obce usunięte.';

-- 2. Usuwanie Tabel
-- Usuwamy wszystkie tabele użytkownika (nie systemowe)
SET @sql = N'';
SELECT @sql += N'DROP TABLE ' + QUOTENAME(TABLE_SCHEMA) 
    + '.' + QUOTENAME(TABLE_NAME) + N'; '
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_TYPE = 'BASE TABLE' AND TABLE_NAME != 'sysdiagrams';
EXEC sp_executesql @sql;
PRINT 'Tabele usunięte.';

-- 3. Usuwanie Procedur Składowanych
-- Szukamy konkretnie Twoich procedur
SET @sql = N'';
SELECT @sql += N'DROP PROCEDURE ' + QUOTENAME(SCHEMA_NAME(schema_id)) 
    + '.' + QUOTENAME(name) + N'; '
FROM sys.procedures
WHERE is_ms_shipped = 0; -- Tylko procedury użytkownika
EXEC sp_executesql @sql;
PRINT 'Procedury usunięte.';

-- 4. Usuwanie Funkcji
-- Funkcje skalarne (FN), tabelaryczne (TF, IF)
SET @sql = N'';
SELECT @sql += N'DROP FUNCTION ' + QUOTENAME(SCHEMA_NAME(schema_id)) 
    + '.' + QUOTENAME(name) + N'; '
FROM sys.objects
WHERE type IN ('FN', 'IF', 'TF') AND is_ms_shipped = 0;
EXEC sp_executesql @sql;
PRINT 'Funkcje usunięte.';

-- 5. Usuwanie Widoków
SET @sql = N'';
SELECT @sql += N'DROP VIEW ' + QUOTENAME(SCHEMA_NAME(schema_id)) 
    + '.' + QUOTENAME(name) + N'; '
FROM sys.views
WHERE is_ms_shipped = 0;
EXEC sp_executesql @sql;
PRINT 'Widoki usunięte.';

-- 6. Usuwanie Typów Tabelarycznych (User-Defined Table Types)
-- Np. OrderListType, jeśli używałeś
SET @sql = N'';
SELECT @sql += N'DROP TYPE ' + QUOTENAME(SCHEMA_NAME(schema_id)) 
    + '.' + QUOTENAME(name) + N'; '
FROM sys.types
WHERE is_user_defined = 1;
EXEC sp_executesql @sql;
PRINT 'Typy danych usunięte.';

PRINT '--- CZYSZCZENIE ZAKOŃCZONE ---';
GO
