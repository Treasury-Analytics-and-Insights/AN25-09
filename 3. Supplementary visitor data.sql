/*
Name: Supplementary visitor data

Purpose: This script creates a supplementary data table for temporary non-spine visitors to NZ. 

Developor: Tim Hughes

Reviewer: Mike Eglinton

Dependencies: This script uses an intermediate table produced by the migration spells module and saved at IDI_Sandpit.[dl-MAA2013-16].[TimH_202506_spell_moves]. 
It also uses a lookup table saved at IDI_Sandpit.[dl-MAA2013-16].[TimH_customs_code_lookup]

Refresh: Needs to use the same refresh as the core dataset. As at October 2025, this means the 202506 refresh

*/

Use IDI_Clean_202506

:setvar idicleanversion "[IDI_Clean_202506]" 
;
---------------------------------------------------------------------------
--First use code from migration spells module to produce visitation spells
---------------------------------------------------------------------------


/* We start with defining arrival-departure spells; this will provide spells of time spent within NZ borders.*/

/* 1. Set cutoff date for the IDI refresh */
with cutoff_date as (
	select top 1 cast(create_date as date) as cutoff_date from $(idicleanversion).sys.tables where name = 'movements'
)
/* 2. Clean movement spells */
,movements_clean as (
	select 
		*
	from (
		select 	
			m.snz_uid as snz_uid
			,m.snz_dol_uid as identity_code
			,m.[dol_mov_carrier_date] as carrier_date
			,m.[dol_mov_carrier_datetime] as carrier_datetime
			,m.[dol_mov_movement_ind] as movement_indicator
			,m.[dol_mov_visa_type_code] as permit_type_code
			,m.[dol_mov_visa_issued_date] as permit_date_issued
			,m.[dol_mov_visa_expiry_date] as permit_date_expiry
			,m.[dol_mov_posted_datetime] as posted_datetime
			/* Only retain successive records where the movement indicators are different, i.e., a departure follows an arrival and vice-versa. Successive records with the same
				movement type is quite likely an error, attempt at correcting a data entry error, or data quality problem. We use descending sort by [dol_mov_posted_datetime] because 
				later records posted for the same move may be corrections issued to previous posted records.
			*/
			,case 
				when lag(m.dol_mov_movement_ind) over (partition by m.snz_uid order by m.[dol_mov_carrier_datetime] asc, [dol_mov_posted_datetime] desc) is null 
					or lag(m.dol_mov_movement_ind) over (partition by m.snz_uid order by m.[dol_mov_carrier_datetime] asc, [dol_mov_posted_datetime] desc) <> m.dol_mov_movement_ind 
				then 1 
				else 0 
			end as retain_flag
		from $(idicleanversion).[dol_clean].[movements] m 
		where m.dol_mov_carrier_date >= cast('1990-01-01' as date) /* Cut-off date for good quality movements data*/
		and not exists 
			(select 1 from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_base] b
			where b.snz_uid = m.snz_uid)
	)x
	where retain_flag = 1 /* Delete "incorrect" movement records. */
)
/* 3. Remove first movement if it is a departure from NZ */
,entry_exit_moves as (
	select *
	from (
		select
			*
			/* Add a sequence number to each successive move */
			,row_number() over (partition by snz_uid order by carrier_datetime asc, posted_datetime desc) as rn
		from movements_clean
	)moves
	where not(rn  = 1 and movement_indicator = 'D') 
	/* Removes the first movement of a person if it is a departure from NZ. For people with only departure, they will be completely removed.*/
)
/* 4. Convert into arrival-departure pairs. Every record is an arrival and its paired departure. If departure has not happened, then this will be null.*/
select 
	snz_uid
	,identity_code
	,permit_type_code
	,permit_date_issued
	,permit_date_expiry
	,arrival_date
	,coalesce(depart_date,'9999-12-30') as depart_date
	/* Calculate duration of spell based on arrival and departure dates. If there is no departure, use IDI refresh date as the cutoff date */
	,datediff(dd, arrival_date, coalesce(depart_date, (select top 1 cutoff_date from cutoff_date) )) as spell_duration
	,datediff(dd, coalesce(depart_date, (select top 1 cutoff_date from cutoff_date)), coalesce(next_arrival_date, (select top 1 cutoff_date from cutoff_date))) as days_out
into [IDI_Sandpit].[Dl-MAA2013-16].[TimH_202506_spell_moves]
from (
	/* Join each pair of arrival and departure, null departure if there are still in NZ. */
	select 
		arrival.snz_uid
		,arrival.identity_code
		,arrival.permit_type_code
		,arrival.permit_date_issued
		,arrival.permit_date_expiry
		,arrival.carrier_datetime as arrival_date
		,departure.carrier_datetime as depart_date
		,lead(arrival.carrier_datetime) over (partition by arrival.snz_uid order by arrival.carrier_datetime) as next_arrival_date
	from 
	(select * from entry_exit_moves where movement_indicator = 'A') arrival
	left join (select * from entry_exit_moves where movement_indicator = 'D') departure
		on (arrival.snz_uid= departure.snz_uid and arrival.rn + 1 = departure.rn)
	where arrival.carrier_datetime <= coalesce(departure.carrier_datetime, '9999-12-30') 
)x;


---------------------------------------------------------------------------
--Create basic structure
---------------------------------------------------------------------------
drop table if exists [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base]

select sm.snz_uid
, permit_type_code
, arrival_date
, depart_date
, spell_duration
, case when year(arrival_date) = year(depart_date) then 1 else 0 end as single_year_spell
, case when year(depart_date)-year(arrival_date) = 1 then 1 else 0 end as two_year_spell
, case when year(depart_date)-year(arrival_date)>1 then 1 else 0 end as threeplus_year_spell

into [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base]

from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_202506_spell_moves] sm

--convert into person-year summaries

drop table if exists [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base2];

with IDs as (select distinct snz_uid from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base])
, years as (select distinct year(arrival_date) as yr from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base] where year(arrival_date) <=2024 and  year(arrival_date)>=1999)

select * 
into [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base2]
from IDs cross join years



--summarise spells into annual data

drop table if exists #year_spell

select snz_uid
, arrival_date
, depart_date
, year(arrival_date) as start_year
, year(depart_date) as end_year
into #year_spell
from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base]


drop table if exists #start_year

-- all spells that start in a year, including those that end in the same year

select 
ys.*
, case	when start_year=end_year then datediff(day,arrival_date,depart_date)
		else datediff(day,arrival_date,datefromparts(start_year, 12, 31))
		end as year_spell_days

into #start_year
from #year_spell ys

drop table if exists #end_year

-- all spells that end in a year, excluding those that start in the same year

select 
ys.*
, datediff(day,datefromparts(end_year,1,1),depart_date) as year_spell_days
into #end_year
from #year_spell ys
where start_year<>end_year

--tot up for each person-year 

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_start_year_visitor_sum]

select snz_uid, 
start_year as yr, 
sum(year_spell_days) as start_year_spell_days
into [IDI_Sandpit].[dl-MAA2013-16].[TimH_start_year_visitor_sum]
from #start_year sy
group by snz_uid, start_year


drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_end_year_visitor_sum]

select snz_uid, 
end_year as yr, 
sum(year_spell_days) as end_year_spell_days
into [IDI_Sandpit].[dl-MAA2013-16].[TimH_end_year_visitor_sum]
from #end_year
group by snz_uid, end_year

--and then populate final table

drop table if exists #departures

select distinct snz_uid
, 1 as departure_flag
, year(depart_date) as departure_yr
into #departures
from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_202506_spell_moves]

drop table if exists #arrivals

select distinct snz_uid
, 1 as arrival_flag
, year(arrival_date) as arrival_yr
into #arrivals
from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_202506_spell_moves]

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_visitor_final];

with setup as
	(
	select vb2.snz_uid
	, vb2.yr
	, case when departure_flag = 1 then 1
		else 0 
		end as departure_in_year
	, case when arrival_flag = 1 then 1
		else 0 
		end as arrival_in_year
	, case when departure_flag = 1 then 1
			when arrival_flag = 1 then 1
		else 0
		end as NZ_presence
	, case when exists
			(
			select 1 from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base] vb
			where vb2.yr > vb.arrival_date 
				and vb2.yr <vb.arrival_date
			)
			then datediff(day,datefromparts(vb2.yr,1,1),datefromparts(vb2.yr,12,31))+1
		when start_year_spell_days is null then end_year_spell_days
		when end_year_spell_days is null then start_year_spell_days
		else start_year_spell_days + end_year_spell_days					
		end as days_in_NZ

	from [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base2] vb2
	left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_start_year_visitor_sum] vs
	on (vb2.snz_uid = vs.snz_uid) and (vb2.yr=vs.yr)
	left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_end_year_visitor_sum] ve
	on (vb2.snz_uid = ve.snz_uid) and (vb2.yr=ve.yr)
	left join #departures d
	on (vb2.snz_uid = d.snz_uid) and (vb2.yr = d.departure_yr)
	left join #arrivals a
	on (vb2.snz_uid = a.snz_uid) and (vb2.yr = a.arrival_yr)
	)

select setup.* 
into [IDI_Sandpit].[dl-MAA2013-16].[TimH_visitor_final]
from setup
where NZ_presence = 1
and days_in_NZ>0



drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_start_year_visitor_sum];

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_end_year_visitor_sum];

drop table if exists [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base2];

drop table if exists [IDI_Sandpit].[Dl-MAA2013-16].[TimH_visitor_base];

ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_visitor_final] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);


