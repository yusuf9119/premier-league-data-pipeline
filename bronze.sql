-- bronze layer
-- gets the raw json files from azure blob into snowflake, untouched

-- one database with a schema for each layer
create database football_db;
create schema football_db.bronze;
create schema football_db.silver;
create schema football_db.gold;


-- stage pointing at my bronze container in azure
-- not putting the real sas token in github
create or replace stage football_db.bronze.football_stage
url ='azure://yusuffootball.blob.core.windows.net/bronze'
credentials = (azure_sas_token ='<your_sas_token_here>')
file_format = (type =json);

-- check snowflake can see the files
list @football_db.bronze.football_stage;


use schema bronze;

-- didn't have a default warehouse so made my own
-- xsmall is plenty, turns itself off after 60s so it doesn't burn credits
CREATE WAREHOUSE IF NOT EXISTS FOOTBALL_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE;

USE WAREHOUSE FOOTBALL_WH;


-- raw tables, one per endpoint
-- whole json goes in the raw column
-- keeping file name and load time so i know where each row came from
create or replace table raw_matches(raw variant,file_name String, loaded_at TIMESTAMP_LTZ);

create or replace table raw_teams(raw variant,file_name String, loaded_at TIMESTAMP_LTZ);

create or replace table raw_standings(raw variant,file_name String, loaded_at TIMESTAMP_LTZ);


-- load the files in
-- copy into skips files it already loaded, so running it again next week
-- only adds the new dated file and doesn't duplicate anything
copy into raw_matches(raw,file_name,loaded_at)
from(select $1,metadata$filename,current_timestamp()
from @football_stage/matches/);

copy into raw_teams(raw,file_name,loaded_at)
from(select $1,metadata$filename,current_timestamp()
from @football_stage/teams/);

copy into raw_standings(raw,file_name,loaded_at)
from(select $1,metadata$filename,current_timestamp()
from @football_stage/standings/);


-- checks
-- each file is one json object so 1 row per table for now, goes up each week
select 'matches' as tbl,count(*) as rows_loaded from raw_matches
union all 
select 'teams', count(*) from raw_teams
union all
select 'standings', count(*) from raw_standings;

-- should be 20 premier league teams
select raw:count::int as team_count from raw_teams;
