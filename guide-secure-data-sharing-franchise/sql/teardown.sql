/*==============================================================================
  Teardown: Secure Data Sharing franchise guide
  Pair-programmed by SE Community + Cortex Code | Expires: 2027-02-07
  Removes only objects created by sql/walkthrough.sql. Dropping the share
  ends every franchisee's access immediately.
==============================================================================*/

USE ROLE ACCOUNTADMIN;
DROP SHARE IF EXISTS SFE_FRANCHISE_SHARE;

USE ROLE SYSADMIN;
DROP DATABASE IF EXISTS SFE_FRANCHISE_HQ;
DROP WAREHOUSE IF EXISTS SFE_SDS_FRANCHISE_WH;

SELECT 'Teardown complete: share, database SFE_FRANCHISE_HQ, and warehouse removed.' AS status;
