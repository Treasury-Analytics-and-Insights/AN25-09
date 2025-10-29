
/*---------------------------------------------------------------------------

Name: 4. Analysis tables

Purpose: This script creates aggregate analysis tables to support Analytical Note 25/09: Transnationalism in Aotearoa New Zealand: Initial Data Assembly

Developer: Tim Hughes

Review: Sarah Crichton

Dependencies: Scripts 1-3 must be run first.

Output: [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

Subsequent use: Output tables are analysed in R (AN25-09.rmd)

---------------------------------------------------------------------------*/


drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

create table [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]
	(
	table_nbr int not null
	, var1 nvarchar(50) null
	, var1_value nvarchar(50) null
	, var2 nvarchar(50) null
	, var2_value nvarchar(50) null
	, var3 nvarchar(50) null
	, var3_value nvarchar(50) null
	, var4 nvarchar(50) null
	, var4_value nvarchar(50) null
	, measure_type nvarchar(50) null
	, measure nvarchar(50) null
	)

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=1

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 1 as table_nbr
, 'yr' as var1
, convert(nvarchar,p.yr) as var1_value
, 'primary presence reason' as var2
, presence_reason as var2_value
, 'individual type' as var3
, case when snz_spine_ind = 1 then 'Spine'
	else 'Non-spine (AU/NZ)'
	end as var3_value
, 'visa category' as var4
, convert(nvarchar,visa_category) as var4_value
, 'count' as measure_type
, count(*) as measure
	from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	on (p.snz_uid = t.snz_uid and p.yr = t.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	on (p.snz_uid = d.snz_uid)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_presence_lookup] pl
	on (p.presence_code = pl.presence_code)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	on (t.visa_code = vl.visa_code)
	where nz_presence = 1
	group by p.yr, presence_reason, snz_spine_ind, visa_category
union 
	select 1 as table_nbr
	, 'yr' as var1
	, convert(nvarchar,yr) as var1_value
	, 'primary presence reason' as var2
	, 'Border crossing' as var2_value
	, 'individual type' as var3
	, 'Non-spine (other)' as var3_value
	, 'visa category' as var4
	, 'Visitor' as var4_value
	, 'count' as measure_type
	, count(*) as measure

	from [IDI_Sandpit].[dl-MAA2013-16].[TimH_visitor_final]
	group by yr



delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=2

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

	select 2 as table_nbr
	, 'yr' as var1
	, convert(nvarchar,yr) as var1_value
	, 'Primary presence reason' as var2
	, primary_presence_reason as var2_value
	, 'old age excluded' as var3
	, old_age_excluded as var3_value
	, 'spine' as var4
	, convert(nvarchar,snz_spine_ind) as var4_value
	, 'count' as measure_type
	, count(*) as measure


from 
	(select p.snz_uid
	, yr
	, snz_spine_ind
	, case when border_inclusion = 1 then 'Border crossing'
		when activity_inclusion = 1 then 'Activity'
		when prior_arrival_inclusion = 1 then 'Prior arrival'
		when preschooler_inclusion = 1 then 'NZ born, under 5'
		when prior_activity_inclusion = 1 then 'Prior activity'
		when future_activity_inclusion = 1 then 'Future activity etc'
		else 'Not present'
		end as primary_presence_reason

	, case when provisional_days_nz > 0
			and non_living_exclusion = 0 
			and  old_age_exclusion = 1 
			and	(border_inclusion = 1
				or activity_inclusion = 1
				or prior_arrival_inclusion = 1
				or preschooler_inclusion = 1
				or prior_activity_inclusion = 1
				or future_activity_inclusion = 1
				)
			then 1 else 0 end as old_age_excluded
		from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
		on (p.snz_uid = d.snz_uid)
	) setup
group by yr, primary_presence_reason, old_age_excluded, snz_spine_ind

--table 3 - count of residential population under different thresholds


delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=3

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 3 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'residence_definition' as var2_value
, 'six_twelve' as var2_value
, 'spine' as var3
, snz_spine_ind as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
where six_twelve = 1
group by yr, snz_spine_ind

union

select 3 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'residence_definition' as var2_value
, 'nine_twelve' as var2_value
, 'spine' as var3
, snz_spine_ind as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
where nine_twelve = 1
group by yr, snz_spine_ind

union

select 3 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'residence_definition' as var2_value
, 'twelve_24_prior' as var2_value
, 'spine' as var3
, snz_spine_ind as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
where twelve_24_prior = 1
group by yr, snz_spine_ind

union

select 3 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'residence_definition' as var2_value
, 'twelve_24_sub' as var2_value
, 'spine' as var3
, snz_spine_ind as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
where twelve_24_sub = 1
group by yr, snz_spine_ind

union

select 3 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'residence_definition' as var2_value
, 'eighteen_36' as var2_value
, 'spine' as var3
, snz_spine_ind as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
where eighteen_36 = 1
group by yr, snz_spine_ind

union

select 3 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'residence_definition' as var2_value
, 'twentyfour_36' as var2_value
, 'spine' as var3
, snz_spine_ind as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
where twentyfour_36 = 1
group by yr, snz_spine_ind

-- note for checkers: the following data is not from the IDI, I have manually inserted it from infoshare so I can compare with the IDI numbers

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] (table_nbr, var1, var1_value, var2, var2_value, var3, var3_value, measure_type, measure)
values (3, 'yr', 1999, 'residence_definition', 'erp', 'spine', 1, 'count', 3835100)
, (3, 'yr', 2000, 'residence_definition', 'erp', 'spine', 1, 'count', 3857700)
, (3, 'yr', 2001, 'residence_definition', 'erp', 'spine', 1, 'count', 3880500)
, (3, 'yr', 2002, 'residence_definition', 'erp', 'spine', 1, 'count', 3948500)
, (3, 'yr', 2003, 'residence_definition', 'erp', 'spine', 1, 'count', 4027200)
, (3, 'yr', 2004, 'residence_definition', 'erp', 'spine', 1, 'count', 4087500)
, (3, 'yr', 2005, 'residence_definition', 'erp', 'spine', 1, 'count', 4133900)
, (3, 'yr', 2006, 'residence_definition', 'erp', 'spine', 1, 'count', 4184600)
, (3, 'yr', 2007, 'residence_definition', 'erp', 'spine', 1, 'count', 4223800)
, (3, 'yr', 2008, 'residence_definition', 'erp', 'spine', 1, 'count', 4259800)
, (3, 'yr', 2009, 'residence_definition', 'erp', 'spine', 1, 'count', 4302600)
, (3, 'yr', 2010, 'residence_definition', 'erp', 'spine', 1, 'count', 4350700)
, (3, 'yr', 2011, 'residence_definition', 'erp', 'spine', 1, 'count', 4384000)
, (3, 'yr', 2012, 'residence_definition', 'erp', 'spine', 1, 'count', 4408100)
, (3, 'yr', 2013, 'residence_definition', 'erp', 'spine', 1, 'count', 4442100)
, (3, 'yr', 2014, 'residence_definition', 'erp', 'spine', 1, 'count', 4516500)
, (3, 'yr', 2015, 'residence_definition', 'erp', 'spine', 1, 'count', 4609400)
, (3, 'yr', 2016, 'residence_definition', 'erp', 'spine', 1, 'count', 4714100)
, (3, 'yr', 2017, 'residence_definition', 'erp', 'spine', 1, 'count', 4813600)
, (3, 'yr', 2018, 'residence_definition', 'erp', 'spine', 1, 'count', 4900600)
, (3, 'yr', 2019, 'residence_definition', 'erp', 'spine', 1, 'count', 4970300)
, (3, 'yr', 2020, 'residence_definition', 'erp', 'spine', 1, 'count', 5072400)
, (3, 'yr', 2021, 'residence_definition', 'erp', 'spine', 1, 'count', 5084600)
, (3, 'yr', 2022, 'residence_definition', 'erp', 'spine', 1, 'count', 5081700)
, (3, 'yr', 2023, 'residence_definition', 'erp', 'spine', 1, 'count', 5200000)
, (3, 'yr', 2024, 'residence_definition', 'erp', 'spine', 1, 'count', 5290000);

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 3 as table_nbr
, 'yr' as var1
, convert(nvarchar,apc_ref_year_nbr) as var1_value
, 'residence_definition' as var2_value
, 'IDI-ERP' as var2_value
, 'spine' as var3
, convert(nvarchar,1) as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from IDI_clean_202506.data.apc_time_series
group by apc_ref_year_nbr;


--table 4 - count of residential population by spine status


delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=4

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 4 as table_nbr
, 'yr' as var1
, convert(nvarchar,r.yr) as var1_value
, 'spine_ind' as var2_value
, convert(nvarchar,snz_spine_ind) as var2_value
, 'presence reason' as var3
, convert(nvarchar,presence_reason) as var3_value
, 'visa category' as var4
, convert(nvarchar,visa_category) as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
on (r.snz_uid = p.snz_uid and r.yr = p.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_transcat] t
on (r.snz_uid = t.snz_uid and r.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_presence_lookup] pl
on (p.presence_code = pl.presence_code)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
on (t.visa_code = vl.visa_code)
where nine_twelve = 1
group by r.yr, snz_spine_ind, presence_reason, visa_category


--table 5 - count of residential population by spine status and age


delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=5

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 5 as table_nbr
, 'yr' as var1
, convert(nvarchar,r.yr) as var1_value
, 'spine_ind' as var2_value
, convert(nvarchar,snz_spine_ind) as var2_value
, 'age' as var3
, convert(nvarchar,age) as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
on (r.snz_uid = b.snz_uid and r.yr = b.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
on (r.snz_uid = p.snz_uid and r.yr = p.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_transcat] t
on (r.snz_uid = t.snz_uid and r.yr = t.yr)
where nine_twelve = 1
group by r.yr, snz_spine_ind, age


-- table 6 - future paths of those with unknown presence type

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=6

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 6 as table_nbr
, 'yr' as var1
, convert(nvarchar,p.yr) as var1_value
, 'status' as var2
, yr_status as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (p.snz_uid = t.snz_uid and p.yr = t.yr)
left join
		(select t.snz_uid
		, t.yr
		, case when deceased = 1 then 'Deceased'
		when nz_presence = 0 then 'Overseas'
		else visa_category
		end as yr_status
		from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
		on (t.snz_uid = p.snz_uid and t.yr = p.yr)
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
		on (t.snz_uid = b.snz_uid and t.yr = b.yr)
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
		on (t.visa_code = vl.visa_code)
		) setup1
on (p.snz_uid = setup1.snz_uid and p.yr=setup1.yr)

join 
		(
		select distinct r.snz_uid
		from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
		on (r.snz_uid = t.snz_uid and r.yr = t.yr)
		where r.yr<2006 
		and t.visa_code = 81 
		and nz_presence = 1
		) setup2
on p.snz_uid = setup2.snz_uid

group by p.yr, yr_status


-- table 7 - comparison of IDI-ERP and 9/12 definitions

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=7

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 7 as table_nbr
, 'r.yr' as var1
, convert(nvarchar,r.yr) as var1_value
, 'IDI ERP' as var2
, convert(nvarchar,apc_resident) as var2_value
, 'nine_twelve' as var3
, convert(nvarchar,nine_twelve) as var3_value
, 'spine' as var4
, convert(nvarchar,snz_spine_ind) as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
on (r.snz_uid = b.snz_uid and r.yr = b.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
on (r.snz_uid = p.snz_uid and r.yr = p.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)

group by r.yr, apc_resident, nine_twelve, snz_spine_ind

-- table 70 - comparison of ltm and 9/12 definitions

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=70

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 70 as table_nbr
, 'r.yr' as var1
, convert(nvarchar,r.yr) as var1_value
, 'twelve_sixteen' as var2
, convert(nvarchar,twelve_sixteen_resident) as var2_value
, 'nine_twelve' as var3
, convert(nvarchar,nine_twelve) as var3_value
, 'spine' as var4
, convert(nvarchar,snz_spine_ind) as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
on (r.snz_uid = b.snz_uid and r.yr = b.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
on (r.snz_uid = p.snz_uid and r.yr = p.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)

group by r.yr, twelve_sixteen_resident, nine_twelve, snz_spine_ind

-- table 8 - binning days in NZ to allow calculation of average

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=8

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 8 as table_nbr
, 'yr' as var1
, convert(nvarchar,p.yr) as var1_value
, 'visa_category' as var2
, convert(nvarchar,visa_category) as var2_value
, 'days_nz_binned' as var3
, convert(nvarchar,5*floor(days_NZ/5)) as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (p.snz_uid = t.snz_uid and p.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
on (t.visa_code = vl.visa_code)
where NZ_presence = 1

group by p.yr, visa_category, 5*floor(days_NZ/5);


-- table 9 - contribution of different activity flags for children

drop table if exists #temp

select p.snz_uid, p.yr
into #temp
from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (p.snz_uid = a.snz_uid and p.yr = a.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
on (p.snz_uid = b.snz_uid and p.yr = b.yr)
where age<18 and any_activity = 1;

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=9;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'activity flag' as var2
, 'Any' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp
group by yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'NIR' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)

where nir_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Labs' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where labs_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'NNPAC' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where nnpac_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Pharma' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where pharma_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'PHO' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where pho_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'NES' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where nes_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'PRIMHD' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where primhd_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'School' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where school_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'MSD' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where msd_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'IR' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where ir_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'ACC' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Hospital' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where hospital_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'CYF' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where CYF_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 9 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'B4SC' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where b4sc_activity = 1
group by t.yr;




-- table 10 - marginal contribution of different activity flags for children if adding in order

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=10

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 10 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'ACC' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 10 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or Hospital' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
		or hospital_activity = 1
		
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 10 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or IR' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
		or hospital_activity = 1
		or ir_activity = 1
		
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]
 
select 10 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or CYF' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
		or hospital_activity = 1
		or ir_activity = 1
		or cyf_activity = 1
		
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 10 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or NES' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
		or hospital_activity = 1
		or ir_activity = 1
		or cyf_activity = 1
		or nes_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 10 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or PHO' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
		or hospital_activity = 1
		or ir_activity = 1
		or cyf_activity = 1
		or nes_activity = 1
		or pho_activity = 1
group by t.yr;


insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 10 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or School' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
		or hospital_activity = 1
		or ir_activity = 1
		or cyf_activity = 1
		or nes_activity = 1
		or pho_activity = 1
		or school_activity = 1
		
group by t.yr;


insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 10 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or Other' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
group by t.yr




-- table 11 - contribution of different activity flags for adults

drop table if exists #temp2

select p.snz_uid, p.yr
into #temp2
from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (p.snz_uid = a.snz_uid and p.yr = a.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
on (p.snz_uid = b.snz_uid and p.yr = b.yr)
where age>=18 and any_activity = 1;

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=11

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Any' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Labs' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where labs_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'NNPAC' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where nnpac_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Pharma' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where pharma_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'PHO' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where pho_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'NES' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where nes_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'PRIMHD' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where primhd_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'School' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where school_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'MSD' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where msd_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'IR' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where ir_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'ACC' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where acc_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Hospital' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where hospital_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Cancer' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where cancer_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Justice' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where moj_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Offender' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where pol_o_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 11 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'activity flag' as var2
, 'Victim' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where pol_v_activity = 1
group by t.yr;


-- table 12 - marginal contribution of different activity flags for adults if adding in order

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=12

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 12 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'IR' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where ir_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 12 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or MSD' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where ir_activity = 1
		or msd_activity = 1
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] 

select 12 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or ACC' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where ir_activity = 1
			or msd_activity = 1
			or acc_activity = 1
			
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] 

select 12 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or Hospital' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where ir_activity = 1
			or msd_activity = 1
			or acc_activity = 1
			or hospital_activity = 1
			
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] 

select 12 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or NES' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)

where		ir_activity = 1
			or msd_activity = 1
			or acc_activity = 1
			or hospital_activity = 1
			or nes_activity = 1
			
group by t.yr

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] 

select 12 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or PHO' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
where		ir_activity = 1
			or msd_activity = 1
			or acc_activity = 1
			or hospital_activity = 1
			or nes_activity = 1
			or pho_activity = 1
			
group by t.yr;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] 

select 12 as table_nbr
, 'yr' as var1
, convert(nvarchar,t.yr) as var1_value
, 'marginal activity' as var2
, 'Or Other' as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure
from #temp2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] a
on (t.snz_uid = a.snz_uid and t.yr = a.yr)
group by t.yr;


--table 13 - age distribution of unknown present type people


delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=13

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 13 as table_nbr
, 'yr' as var1
, convert(nvarchar,r.yr) as var1_value
, 'spine_ind' as var2_value
, convert(nvarchar,snz_spine_ind) as var2_value
, 'age' as var3
, convert(nvarchar,age) as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
on (r.snz_uid = b.snz_uid and r.yr = b.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
on (r.snz_uid = p.snz_uid and r.yr = p.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_transcat] t
on (r.snz_uid = t.snz_uid and r.yr = t.yr)
where visa_code = 81
group by r.yr, snz_spine_ind, age


--table 14 - days_NZ distribution for those in IDI-ERP but not nine_twelve

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=14

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 14 as table_nbr
, 'yr' as var1
, convert(nvarchar,r.yr) as var1_value
, 'days_nz' as var2_value
, convert(nvarchar,days_nz) as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
on (r.snz_uid = b.snz_uid and r.yr = b.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
on (r.snz_uid = p.snz_uid and r.yr = p.yr)
where r.yr>2005
and APC_resident = 1
and nine_twelve = 0
group by r.yr, days_NZ


--table 15 - visa category and presence reason for those in nine_twelve but not IDI-ERP

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=15

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 15 as table_nbr
, 'yr' as var1
, convert(nvarchar,r.yr) as var1_value
, 'visa_category' as var2_value
, convert(nvarchar,visa_category) as var2_value
, 'presence reason' as var3
, convert(nvarchar,presence_reason) as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
on (r.snz_uid = b.snz_uid and r.yr = b.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
on (r.snz_uid = p.snz_uid and r.yr = p.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_presence_lookup] pl
on (p.presence_code = pl.presence_code)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_transcat] t
on (r.snz_uid = t.snz_uid and r.yr = t.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_visa_code_lookup] vl
on (t.visa_code = vl.visa_code)
where r.yr>2005
and APC_resident = 0
and nine_twelve = 1
and snz_spine_ind = 1
group by r.yr, visa_category, presence_reason



-- table 16 - future paths of students arriving

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=16

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 16 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'arrival_year' as var2
, convert(nvarchar,arrival_year) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select distinct snz_uid, min(yr) as arrival_year
		from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t1
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
		on (t1.visa_code = vl.visa_code)
		where visa_category = 'Student'
		and yr>2000
		group by snz_uid
		) setup
on b.snz_uid = setup.snz_uid
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (b.snz_uid = t.snz_uid and b.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
on (t.transcat_code = tl.transcat_code)
group by b.yr,arrival_year,tl.transcat


-- table 17 - future paths of temporary workers arriving

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=17

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 17 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'arrival_year' as var2
, convert(nvarchar,arrival_year) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select distinct snz_uid, min(yr) as arrival_year
		from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t1
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
		on (t1.visa_code = vl.visa_code)
		where visa_category = 'Non-residential work'
		and yr>2000
		group by snz_uid
		) setup
on b.snz_uid = setup.snz_uid
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (b.snz_uid = t.snz_uid and b.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
on (t.transcat_code = tl.transcat_code)
group by b.yr,arrival_year,tl.transcat


-- table 18 - future paths of residents arriving

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis] where table_nbr=18

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]

select 18 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'arrival_year' as var2
, convert(nvarchar,arrival_year) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, null as var4
, null as var4_value
, 'count' as measure_type
, count(*) as measure

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select distinct snz_uid, min(yr) as arrival_year
		from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t1
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
		on (t1.visa_code = vl.visa_code)
		where visa_category = 'Resident'
		and yr>2000
		group by snz_uid
		) setup
on b.snz_uid = setup.snz_uid
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (b.snz_uid = t.snz_uid and b.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
on (t.transcat_code = tl.transcat_code)
group by b.yr,arrival_year,tl.transcat


select * from [IDI_Sandpit].[DL-MAA2013-16].[TimH_analysis]
--where table_nbr in (15)
order by table_nbr, var1_value, var2_value



