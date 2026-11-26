-- 02_seed_organisation.sql
SET IDENTITY_INSERT officers ON;
INSERT INTO officers (officer_id, station_id, full_name, badge_number, [rank], duty_status) VALUES
 (1, 1,'Tariq Mahmood','GB-1001','Superintendent','Active'),
 (2, 1,'Ayesha Khan','GB-1002','Inspector','Active'),
 (3, 1,'Bilal Ahmed','GB-1003','Sub-Inspector','Active'),
 (4, 1,'Hina Raza','GB-1004','Sub-Inspector','On Leave'),
 (5, 2,'Imran Sheikh','MT-2001','Superintendent','Active'),
 (6, 2,'Sana Malik','MT-2002','Inspector','Active'),
 (7, 2,'Usman Ali','MT-2003','Sub-Inspector','Active'),
 (8, 2,'Farhan Qureshi','MT-2004','Assistant Sub-Inspector','Retired'),
 (9, 3,'Nadia Hussain','AN-3001','Inspector','Active'),
 (10,3,'Kamran Butt','AN-3002','Sub-Inspector','Active'),
 (11,3,'Zainab Iqbal','AN-3003','Inspector','Active'),
 (12,3,'Asad Javed','AN-3004','Sub-Inspector','Active');
SET IDENTITY_INSERT officers OFF;

SET IDENTITY_INSERT areas ON;
INSERT INTO areas (area_id, area_name, station_id) VALUES
 (1,'Gulberg',1),(2,'Garden Town',1),(3,'Model Town',2),(4,'Township',2),(5,'Anarkali',3);
SET IDENTITY_INSERT areas OFF;

SET IDENTITY_INSERT locations ON;
INSERT INTO locations (location_id, area_id, address, latitude, longitude) VALUES
 (1, 1,'Main Boulevard, near Liberty Market',31.510400,74.343800),
 (2, 1,'MM Alam Road, outside a restaurant',31.512300,74.349100),
 (3, 1,'Gulberg III, residential street 12',31.517800,74.350200),
 (4, 2,'Garden Town, Block B shop row',31.499600,74.322500),
 (5, 3,'Model Town, Link Road market',31.484200,74.324700),
 (6, 3,'Model Town, Block C house 45',31.481900,74.330100),
 (7, 4,'Township, Sector A-2 bus stop',31.449800,74.304100),
 (8, 4,'Township, main commercial area',31.452600,74.309700),
 (9, 5,'Anarkali Bazaar, food street',31.567500,74.311200),
 (10,5,'Mall Road, near the bank',31.563900,74.319800);
SET IDENTITY_INSERT locations OFF;
GO