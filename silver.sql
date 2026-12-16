-- silver matches
-- flatten the matches array so each match is its own row
-- then remove duplicates (every weekly file has all 380 matches in it)

create or replace table silver.matches as
with all_matches as (
  select 
  m.value:id::int as match_id,
  m.value:utcDate::timestamp as match_date,
  m.value:matchday::int as matchday,
    m.value:status::string as status,
    m.value:homeTeam.id::int as home_team_id,
    m.value:homeTeam.shortName::string as home_team,
    m.value:awayTeam.id::int as away_team_id,
    m.value:awayTeam.shortName::string as away_team,
    m.value:score.fullTime.home::int as home_goals,
    m.value:score.fullTime.away::int as away_goals,
    m.value:score.winner::string as winner,
    r.file_name,
    r.loaded_at,
    row_number() over (partition by m.value:id::int order by r.loaded_at desc) as rn
  from bronze.raw_matches r,
  lateral flatten(input => r.raw:matches) m
)
select * exclude rn
from all_matches
where rn = 1;

-- checks
select count(*), count(distinct match_id) from silver.matches;  -- should both be 380
select status, count(*) from silver.matches group by status;
select * from silver.matches where status = 'FINISHED' and home_goals is null;  -- should be empty


-- silver teams
-- same idea, flatten the teams array

create or replace table silver.teams as
with all_teams as (
  select
    t.value:id::int as team_id,
    t.value:name::string as team_name,
    t.value:shortName::string as short_name,
    t.value:tla::string as tla,
    t.value:venue::string as stadium,
    r.loaded_at,
    row_number() over (partition by t.value:id::int order by r.loaded_at desc) as rn
  from bronze.raw_teams r,
  lateral flatten(input => r.raw:teams) t
)
select * exclude rn
from all_teams
where rn = 1;

select count(*) from silver.teams;  -- should be 20

-- check every team in matches actually exists in teams (should be empty)
select distinct home_team_id
from silver.matches
where home_team_id not in (select team_id from silver.teams);


-- silver standings
-- this one is nested twice: standings -> table
-- only want the TOTAL table (not home/away)
-- grabbing the date from the filename so i keep each week's table

create or replace table silver.standings as
with all_standings as (
  select
    to_date(regexp_substr(r.file_name, '[0-9]{8}'), 'YYYYMMDD') as snapshot_date,
    s.value:type::string as table_type,
    p.value:position::int as position,
    p.value:team.id::int as team_id,
    p.value:team.shortName::string as team_name,
    p.value:playedGames::int as played,
    p.value:won::int as won,
    p.value:draw::int as drawn,
    p.value:lost::int as lost,
    p.value:goalsFor::int as goals_for,
    p.value:goalsAgainst::int as goals_against,
    p.value:points::int as points,
    r.loaded_at
  from bronze.raw_standings r,
  lateral flatten(input => r.raw:standings) s,
  lateral flatten(input => s.value:table) p
)
select * exclude table_type
from all_standings
where table_type = 'TOTAL';

select snapshot_date, count(*) from silver.standings group by snapshot_date;  -- 20 per week

-- sanity check, points should be 3*won + drawn (empty unless a team got a points deduction)
select * from silver.standings where points <> won * 3 + drawn;

