PRAGMA busy_timeout = 5000;
DELETE FROM ApiKeys WHERE Name = 'HomelabAutomation';
INSERT INTO ApiKeys (DateCreated, DateLastActivity, Name, AccessToken)
VALUES (datetime('now'), datetime('now'), 'HomelabAutomation', '${API_KEY_JELLYFIN}');
