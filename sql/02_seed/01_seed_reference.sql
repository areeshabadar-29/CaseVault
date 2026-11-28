-- 01_seed_reference.sql
SET IDENTITY_INSERT roles ON;
INSERT INTO roles (role_id, role_name, description) VALUES
 (1,'Admin','Manages users and system settings'),
 (2,'Station Commander','Supervisor: reviews incidents, assigns officers, approves leave'),
 (3,'Investigating Officer','Works on assigned cases'),
 (4,'Evidence Custodian','Handles evidence custody and transfers'),
 (5,'Auditor','Read-only access to audit data');
SET IDENTITY_INSERT roles OFF;

SET IDENTITY_INSERT police_stations ON;
INSERT INTO police_stations (station_id, station_name, address, phone) VALUES
 (1,'Gulberg Police Station','Main Boulevard, Gulberg III, Lahore','042-35711001'),
 (2,'Model Town Police Station','Block C, Model Town, Lahore','042-35832002'),
 (3,'Anarkali Police Station','Mall Road, Anarkali, Lahore','042-37352003');
SET IDENTITY_INSERT police_stations OFF;

SET IDENTITY_INSERT crime_categories ON;
INSERT INTO crime_categories (category_id, category_name, description) VALUES
 (1,'Theft','Taking property without force'),
 (2,'Robbery','Taking property by force or threat'),
 (3,'Assault','Physical attack on a person'),
 (4,'Burglary','Unlawful entry into a building to commit a crime'),
 (5,'Fraud','Deception for financial gain'),
 (6,'Vehicle Theft','Theft of a car or motorcycle');
SET IDENTITY_INSERT crime_categories OFF;

SET IDENTITY_INSERT case_statuses ON;
INSERT INTO case_statuses (status_id, status_name) VALUES
 (1,'Open Unassigned'),(2,'Open Assigned'),(3,'Under Investigation'),
 (4,'On Hold'),(5,'Closed'),(6,'Reopened');
SET IDENTITY_INSERT case_statuses OFF;

SET IDENTITY_INSERT incident_statuses ON;
INSERT INTO incident_statuses (incident_status_id, status_name) VALUES
 (1,'Reported'),(2,'Under Review'),(3,'Case Opened'),
 (4,'Duplicate'),(5,'No Investigation Required'),(6,'Invalid');
SET IDENTITY_INSERT incident_statuses OFF;
GO