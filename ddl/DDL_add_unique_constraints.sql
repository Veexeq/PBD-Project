ALTER TABLE [Categories]
ADD CONSTRAINT [UQ_Categories_CategoryName] UNIQUE ([CategoryName]);
GO

ALTER TABLE [Materials]
ADD CONSTRAINT [UQ_Materials_MaterialName] UNIQUE ([MaterialName]);
GO

ALTER TABLE [Status]
ADD CONSTRAINT [UQ_Status_StatusName] UNIQUE ([StatusName]);
GO

ALTER TABLE [Cities]
ADD CONSTRAINT [UQ_Cities_CityName] UNIQUE ([CityName]);
GO

ALTER TABLE [Occupations]
ADD CONSTRAINT [UQ_Occupations_OccupationName] UNIQUE ([OccupationName]);
GO