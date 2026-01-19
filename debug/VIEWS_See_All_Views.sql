USE u_wtrybus;
GO

DECLARE @NazwaWidoku NVARCHAR(MAX);
DECLARE @Sql NVARCHAR(MAX);

-- 1. Definiujemy kursor, kt�ry pobierze nazwy wszystkich widok�w (Schema + Nazwa)
DECLARE kursor_widokow CURSOR FOR
SELECT QUOTENAME(TABLE_SCHEMA) + '.' + QUOTENAME(TABLE_NAME)
FROM INFORMATION_SCHEMA.VIEWS;

OPEN kursor_widokow;

-- 2. Pobieramy pierwszy widok
FETCH NEXT FROM kursor_widokow INTO @NazwaWidoku;

-- 3. P�tla wykonuj�ca si� dop�ki s� widoki
WHILE @@FETCH_STATUS = 0
BEGIN
    -- Budujemy dynamiczne zapytanie: Wy�wietl nazw� widoku, a potem jego dane
    -- U�ywamy TOP 100 dla bezpiecze�stwa (�eby nie zatka� bazy, je�li widok ma miliony wierszy)
    SET @Sql = 'SELECT ''' + @NazwaWidoku + ''' AS [Nazwa Widoku]; 
                SELECT TOP 100 * FROM ' + @NazwaWidoku + ';';
    
    -- Wykonujemy zapytanie
    EXEC sp_executesql @Sql;

    -- Pobieramy kolejny widok
    FETCH NEXT FROM kursor_widokow INTO @NazwaWidoku;
END;

-- 4. Sprz�tanie po kursorze
CLOSE kursor_widokow;
DEALLOCATE kursor_widokow;
