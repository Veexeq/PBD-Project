USE u_wtrybus;
GO

EXEC sp_MSforeachtable 'SELECT ''?'' as NazwaTabeli; SELECT * FROM ?';
