/*---------------------------------------------------------------------------

Name: 2. Reason for presence

Purpose: This script assigns a legal basis for presence in New Zealand, to supplement the tables defining presence and residence.

Developer: Tim Hughes

Review: Sarah Crichton

Dependencies: Requires outputs from script 1. Presence and residence:
[IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence]
[IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics]

Requires migration spells module aligned with relevant refresh
Requires TimH_visa_code_lookup.csv and TimH_visa_code_mapping.csv and TimH_customs_code_lookup to be imported into sandpit from I:\MAA2013-16 Citizen pathways through human services\TimHughes\Fiscal Implications of Transnationalism\2.Data assembly

Main Outputs:

[IDI_Sandpit].[dl-MAA2013-16].[TimH_transcat]
- defines the legal basis for each person' presence in the country, as well as their transnational state 

[IDI_Sandpit].[dl-MAA2013-16].[TimH_visas]
- provides more detailed information about why someone's visa, if not a citizen

---------------------------------------------------------------------------*/

Use IDI_Clean_202506

-- set query to sqlcmd mode

:setvar migration_spells "[IDI_Community].[cm_read_MBIE_MIGRATION_SPELLS].[mbie_migration_spells_202506]"



---------------------------------------------------------------------------
--Retrieve visa information for migrants and visitors (on spine)
---------------------------------------------------------------------------
/*
The first stage of this script uses the migration spells table to retrieve information about visa types.
Visas are simplified into a custom typology to categorise each migration spell 
The typology is designed to provide a hierarchy from most connected to NZ (citizen 0 or permanent resident 1) to least (visitor 6, then unlawful 7). 
The hierarchy is saved at [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] and is mapped to the categories in the migration_spells module at [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_mapping]
Both were imported using the wizard rather than with code
*/

drop table if exists #m1

create table #m1
	(
	snz_uid int not null
	, application_number int not null
	, spell_id varchar(255) not null
	, spell_start date null
	, spell_end date null
	, visa_code int not null
	)

insert into #m1
select m.snz_uid
--apply the migration spells module business rules to select most relevant visa application to characterise the spell
, case when spell_app_number is not null then spell_app_number else m.application_number end as application_number
, newid() as spell_id
, m.spell_start
, m.spell_end
, v.visa_code
from $(migration_spells) m
join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_mapping] v
on m.application_category = v.application_category
and m.visa_type = v.visa_type
and m.application_type = v.application_type
and m.application_substream = v.application_substream

-- now find the spell in each year with the visa code at the highest point on the hierarchy, or the earliest spell if there are ties

drop table if exists #m2;

with setup as
	(
	select
	b.snz_uid
	, b.yr
	, m1.spell_id
	, m1.application_number
	, m1.visa_code
	, row_number() over(partition by b.snz_uid, b.yr order by visa_code asc, spell_start asc) as rn
	from [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
	join #m1 m1
	on 
		(
		b.snz_uid = m1.snz_uid 
		and b.yr >= year(m1.spell_start) 
		and b.yr <= year(m1.spell_end)
		) 
	)

select
snz_uid
, yr
, spell_id
, application_number
, visa_code
into #m2
from setup	
where rn = 1;

-- for each spell, find the visa to date at the highest point in the hierarchy (i.e the lowest number)

drop table if exists #m3

create table #m3
	(
	snz_uid int not null
	, application_number int null
	, spell_id varchar(255) not null
	, spell_start date null
	, spell_end date null
	, lowest_visa_code_to_date int not null
	)

insert into #m3
select 
m1.snz_uid
, m1.application_number
, m1.spell_id
, m1.spell_start
, m1.spell_end
,	(	
	select min(m1a.visa_code) 
	from #m1 m1a 
	where m1.snz_uid = m1a.snz_uid
	and m1a.spell_start <= m1.spell_start
	) as lowest_visa_code_to_date

from #m1 m1;

-- replace visa code with highest ever for the ambiguous 'returning resident' codes

drop table if exists #m4

create table #m4
	(
	snz_uid int not null
	, yr int not null
	, application_number int null
	, spell_id varchar(255) not null
	, spell_start date null
	, spell_end date null
	, visa_code int not null
	)

insert into #m4
select
m2.snz_uid
, m2.yr
, m2.application_number
, m2.spell_id
, spell_start
, spell_end
, case	when m2.visa_code in (15,25) then m3.lowest_visa_code_to_date 
		else m2.visa_code 
		end as visa_code

from #m2 m2
left join #m3 m3
on (m2.spell_id = m3.spell_id)
;


-- identify primary applicant characteristics

drop table if exists #primary_app1

create table #primary_app1
	(
	snz_uid int not null
	, application_number int null
	, spell_id varchar(255) not null
	, primary_applicant_uid int null
	)

insert into #primary_app1

select distinct m4.snz_uid
, m4.application_number
, m4.spell_id
, d.snz_uid as primary_applicant_uid

from #m4 m4
left join 
	(select snz_application_uid, snz_uid
	from dol_clean.decisions 
	where dol_dec_applicant_type_code = 'P'
	) d
on m4.application_number = d.snz_application_uid;

drop table if exists #primary_app2

create table #primary_app2
	(
	snz_uid int not null
	, application_number int null
	, spell_id varchar(255) not null
	, primary_applicant_uid int null
	, primary_app_occupation_code varchar(6) null
	, primary_app_occupation_standard char(1) null
	, primary_app_occupation_name varchar(80) null
	, primary_app_occupation_priority bit null
	, primary_app_occupation_skill_level_code char(1) null
	, primary_app_nationality_code char(2) null
	, primary_app_birth_yr smallint null
	, primary_app_hourly_rate decimal(13,2) null
	, primary_app_work_hours decimal(13,2) null
	)

insert into #primary_app2
select distinct
m4.snz_uid
, m4.application_number
, m4.spell_id
, p1.primary_applicant_uid
, o.dol_occ_occ_code as primary_app_occupation_code
, o.dol_occ_occ_standard_code as primary_app_occupation_standard
, o.dol_occ_occ_text as primary_app_occupation_name
, o.dol_occ_priority_ind as primary_app_occupation_priority
, o.dol_occ_skill_level_code as primary_app_occupation_skill_level_code
, d.dol_dec_nationality_code as primary_app_nationality_code
, d.dol_dec_birth_year_nbr as primary_app_birth_yr
, d.dol_dec_hourly_rate as primary_app_hourly_rate
, d.dol_dec_hrs_work_per_week as primary_app_work_hours

from #m4 m4
left join #primary_app1 p1
on (m4.spell_id = p1.spell_id)
left join (select * from dol_clean.decisions where dol_dec_applicant_type_code = 'P') d
on (p1.application_number = d.snz_application_uid and p1.primary_applicant_uid = d.snz_uid)
left join dol_clean.occupations o
on (p1.application_number = o.snz_application_uid and p1.primary_applicant_uid = o.snz_uid)


-- apply the visa information to the core data structure

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas1]

create table [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas1]
	(
	snz_uid int not null
	, yr int not null
	, migration_spell_flag bit not null
	, visa_code int null
	, application_number int null
	, primary_applicant_uid int null
	, primary_app_occupation_code varchar(6) null
	, primary_app_occupation_standard char(1) null
	, primary_app_occupation_name varchar(80) null
	, primary_app_occupation_priority bit null
	, primary_app_occupation_skill_level_code char(1) null
	, primary_app_nationality_code char(2) null
	, primary_app_birth_yr smallint null
	, primary_app_hourly_rate decimal(13,2) null
	, primary_app_work_hours decimal(13,2) null
	)


insert into [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas1]
select p.snz_uid
, p.yr
, case when m4.visa_code is not null then 1 else 0 end as migration_spell_flag
, case	when nz_presence = 0 then 91
-- 91 is the code for NA. Death information is missing for a small number of people, so assume anyone over the age of 110 is deceased.
		when d.birth_citizen = 1 then 00
-- 00 is the code for citizen by birth
		when p.yr<2010 and m4.visa_code in (11,12,13,14,15) then 24
-- Permanent residency was only introduced in 2010, so for the small number of people with a migration spell spanning pre- and post 2010 coded as permanent residency, treat pre-2010 as residency instead
		when m4.visa_code is not null then m4.visa_code
		else 81 end as visa_code
-- 81 is the code for unknown
, m4.application_number
, primary_applicant_uid
, primary_app_occupation_code
, primary_app_occupation_standard
, primary_app_occupation_name
, primary_app_occupation_priority
, primary_app_occupation_skill_level_code
, primary_app_nationality_code
, primary_app_birth_yr
, primary_app_hourly_rate
, primary_app_work_hours

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
left join #m4 m4
on (p.snz_uid = m4.snz_uid and p.yr = m4.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (p.snz_uid = d.snz_uid)
left join #primary_app2 p2
on (p2.spell_id = m4.spell_id)

---------------------------------------------------------------------------
--Update visa information with passport information
---------------------------------------------------------------------------
/*
The first stage leaves a lot of people with an unknown basis for their presence.
Many of these are Australians etc who are issued a visa at the border and so aren't included in the migration_spells data. 
Some unknowns are also people with NZ passports but with no record of birth in NZ - probably because they are an overseas-born child of a citizen, or becasue they migrated and gained citizenship before 2000 or so
Next step amends the visas table to reduce the number of unknowns by pulling visa and passport data from the DOL_movements table.
This uses the custom lookup table [IDI_Sandpit].[DL-MAA2013-16].[TimH_customs_code_lookup], imported using the wizard

Note that subsequent analysis has identified a small number of records in the customs journey table not matched by the dol movements table, leaving an unknown reason for presence. 
A future update could usefully address this minor issue.

*/
drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas2];

with setup as
	(
	select snz_uid
	, yr
	from [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas1]
	where visa_code = 81
	)
-- find most recent arrival in or before the person-year
, setup2 as
	(
	select a.*
	, max(dol_mov_carrier_datetime) as dol_mov_carrier_datetime
	from setup a
	left join dol_clean.movements b
	on (a.snz_uid = b.snz_uid)
	and (a.yr >= year(b.dol_mov_carrier_datetime))
	where b.dol_mov_movement_ind = 'A'
	group by a.snz_uid, yr
	)
-- and the associated carrier ID
, setup3 as
	(
	select a.snz_uid
	, a.yr
	, max(dol_mov_carrier_id_nbr) as dol_mov_carrier_id_nbr
	from setup2 a
	left join dol_clean.movements b
	on (a.snz_uid = b.snz_uid) 
	and (a.dol_mov_carrier_datetime = b.dol_mov_carrier_datetime)
	group by a.snz_uid, a.yr
	)
--then find the visa code from the arrival
, setup4 as
	(
	select distinct a.snz_uid
	, yr
	, case when dol_mov_issuer_country_code = 'AU' then 41 else c.visa_code end as visa_code
-- The customs_code is often null for Australians, and changed from A prior to 2011 and usually R thereafter, so assign code 41 directly (A.Australian)
	from setup3 a
	left join dol_clean.movements b
	on (a.snz_uid = b.snz_uid) and (a.dol_mov_carrier_id_nbr = b.dol_mov_carrier_id_nbr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_customs_code_lookup] c
	on (b.dol_mov_visa_type_code = c.customs_code)
	)
-- and find if there is any evidence of the person ever entering the country on a NZ passport in or before the person-year
, setup5 as
	(
	select distinct s.snz_uid, s.yr, 1 as ever_NZ_passport
	from setup s
	left join dol_clean.movements m
	on (s.snz_uid = m.snz_uid)
	and (s.yr >= year(m.dol_mov_carrier_datetime))
	where dol_mov_nationality_code = 'NZ'
	)

select distinct v.snz_uid
, v.yr
-- use birth_citizen visa_code if it exists
, case	when v.visa_code = 0 
			then v.visa_code
-- infer non-birth citizenship if evidence of holding a NZ passport before person-year
		when s5.ever_NZ_passport = 1 
			then 01
-- otherwise use the original migration_spells visa_code if it exists
		when v.visa_code <> 81 
			then v.visa_code
-- or if that doesn't exist, use most recent arrival data
		when s4.visa_code is not null 
			then s4.visa_code
-- or else leave unknown - these appear mostly to be citizens/residents who don't have a NZ birth registered 
--and haven't left the country so can't impute citizenship from passport
		else 81
		end as visa_code

into [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas2]
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas1] v
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
on (v.snz_uid = p.snz_uid and v.yr = p.yr)
left join setup4 s4
on (v.snz_uid = s4.snz_uid) and (v.yr = s4.yr)
left join setup5 s5
on (v.snz_uid = s5.snz_uid) and (v.yr = s5.yr);


--now find lowest_visa_code to date

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas3];

create table [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas3]
	(snz_uid int not null
	,yr int not null
	,visa_code int null
	,lowest_visa_code_to_date int null
	);

insert into [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas3]

select v2.snz_uid
, v2.yr
, v2.visa_code
,	(
	select min(visa_code) 
	from [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas2] v2a
	where v2.snz_uid = v2a.snz_uid
	and v2.yr >= v2a.yr
	) as lowest_visa_code_to_date
		
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas2] v2;

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas2]

---------------------------------------------------------------------------
--Then create final visas table with information for each person and the primary applicant, if different
---------------------------------------------------------------------------

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas]

create table [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas]
	(snz_uid int not null
	, yr int not null
	, visa_code int null
	, lowest_visa_code_to_date int null
	, migration_spell_flag bit not null
	, application_number int null
	, occupation_code varchar(6) null
	, occupation_standard char(1) null
	, occupation_name varchar(80) null
	, occupation_priority bit null
	, occupation_skill_level_code char(1) null
	, nationality_code char(2) null
	, hourly_rate decimal(13,2) null
	, work_hours decimal(13,2) null
	, primary_applicant_uid int null
	, primary_applicant_relationship varchar(255) null
	, primary_app_occupation_code varchar(6) null
	, primary_app_occupation_standard char(1) null
	, primary_app_occupation_name varchar(80) null
	, primary_app_occupation_priority bit null
	, primary_app_occupation_skill_level_code char(1) null
	, primary_app_nationality_code char(2) null
	, primary_app_birth_yr smallint null
	, primary_app_hourly_rate decimal(13,2) null
	, primary_app_work_hours decimal(13,2) null
	constraint pk_id_yr_v primary key (snz_uid,yr)
	);

insert into [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas]

select v1.snz_uid
, v1.yr
, v3.visa_code
, v3.lowest_visa_code_to_date
, v1.migration_spell_flag
, v1.application_number
, o.dol_occ_occ_code as occupation_code
, o.dol_occ_occ_standard_code as occupation_standard
, o.dol_occ_occ_text as occupation_name
, o.dol_occ_priority_ind as occupation_priority
, o.dol_occ_skill_level_code as occupation_skill_level_code
, d.dol_dec_nationality_code as nationality_code
, d.dol_dec_hourly_rate as hourly_rate
, d.dol_dec_hrs_work_per_week as work_hours
, v1.primary_applicant_uid
--infer relationships for family groups based on ages - to check with MBIE if this is appropriate
, case  when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then 'Self'
		when v1.primary_app_birth_yr - g.birth_yr >20 then 'Presumed Parent'
		when g.birth_yr - v1.primary_app_birth_yr >20 then 'Presumed Child'
		else 'Presumed Spouse'
		end as relationship_to_primary_applicant
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else v1.primary_app_occupation_code
		end as primary_app_occupation_code
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else v1.primary_app_occupation_standard
		end as primary_app_occupation_standard
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else v1.primary_app_occupation_name
		end as primary_app_occupation_name
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else v1.primary_app_occupation_priority
		end as primary_app_occupation_priority
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else v1.primary_app_occupation_skill_level_code
		end as primary_app_occupation_skill_level_code
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else v1.primary_app_nationality_code
		end as primary_app_nationality_code
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else primary_app_birth_yr
		end as primary_app_birth_yr
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else v1.primary_app_hourly_rate
		end as primary_app_hourly_rate
, case	when v1.migration_spell_flag = 0 then null
		when v1.snz_uid = v1.primary_applicant_uid then null
		else v1.primary_app_work_hours
		end as primary_app_work_hours

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas1] v1
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas3] v3
on (v1.snz_uid = v3.snz_uid and v1.yr = v3.yr)
left join
--need to tidy up decisions table to remove a very small number of rows not uniquely identified by snz_uid and application number,
-- in order to avoiding breaching primary key constraint for this table (one row per person-year combination)
	(select * from 
		(select *, row_number() over (partition by snz_uid, snz_application_uid order by dol_dec_birth_year_nbr) as rn from dol_clean.decisions 
		) t
	where rn=1
	)d
on (v1.snz_uid = d.snz_uid and v1.application_number = d.snz_application_uid)
left join dol_clean.occupations o
on (v1.application_number = o.snz_application_uid and v1.snz_uid = o.snz_uid)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] g
on (v1.snz_uid = g.snz_uid)

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas1];
drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas3];

ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);

---------------------------------------------------------------------------
--Determine transnational state and assemble information together into final table
---------------------------------------------------------------------------

--the next stage combines information about residence, presence and the basis for presence into a transnational state classification

drop table if exists #transcat;

select r.snz_uid
, r.yr
, visa_code
, lowest_visa_code_to_date
, case	when not_yet_born = 1 then 1 --'Not yet born'
		when deceased = 1 then 2 --'Deceased'
		when age>110 then 3 --'Presumed Deceased'
		when nine_twelve = 1 and birth_citizen = 1 then 4 --'Resident Birth Citizen'
		when nine_twelve = 1 and lowest_visa_code_to_date = 1 then 5 --'Resident Non-birth Citizen'
		when nine_twelve = 1 and lowest_visa_code_to_date <= 15 then 6 --'Resident Permanent Resident'
		when nine_twelve = 1 and lowest_visa_code_to_date <= 26 then 7 --'Resident Resident'
		when nine_twelve = 1 and lowest_visa_code_to_date <=39 then 8 --'Resident Temp'
		when nine_twelve = 1 and lowest_visa_code_to_date = 41 then 9 --'Resident Australian'
		when nine_twelve = 1 and lowest_visa_code_to_date <=71 then 10 --'Resident Student/Other'
		when nine_twelve = 1 and lowest_visa_code_to_date <=91 then 11 --'Resident Unknown'
		
		when nine_twelve = 0 and born_in_NZ = 1  then 12 --'Diasporic Birth Citizen'
		when nine_twelve = 0 and lowest_visa_code_to_date = 1 then 13 --'Diasporic Non-birth Citizen'
		when nine_twelve = 0 and lowest_visa_code_to_date <=15 then 14 --'Diasporic Permanent Resident'
		when nine_twelve = 0 and lowest_visa_code_to_date <=26 then 15 --'Former Resident'

		when nine_twelve = 0 and p.nz_presence = 1 and visa_code <=39 then  16 -- 'Non-resident Temporary Worker'
		when nine_twelve = 0 and p.nz_presence = 1 and visa_code = 41 then  17 -- 'Visiting Australian'
		when nine_twelve = 0 and p.nz_presence = 1 and visa_code <= 64 then  18 -- 'Non-resident Student/Other'
		when nine_twelve = 0 and p.nz_presence = 1 and visa_code <= 73 then  19 -- 'Visitor'

		when p.nz_presence = 0 and lowest_visa_code_to_date <=39 then 20 --'Former Temp'
		when p.nz_presence = 0 and lowest_visa_code_to_date <=64 then 21 --'Former Visitor/Other'
		when p.nz_presence = 0 and lowest_visa_code_to_date <=91 then 22 --'Future Something'
		
	else 23 --'other'
	end as transcat_code

into #transcat
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] r
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_visas] v
on (r.snz_uid = v.snz_uid and r.yr = v.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on (r.snz_uid = d.snz_uid)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
on (r.snz_uid = p.snz_uid and r.yr = p.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
on (r.snz_uid = b.snz_uid and r.yr = b.yr)

-- and then summarise transnational history

drop table if exists #transcat2;

with setup as
	(
	select *
	, lag(transcat_code,1,null) over(partition by snz_uid order by yr) as previous_year_transcat_code
	from #transcat
	)

select *
, case when previous_year_transcat_code <>transcat_code then 1 else 0 end as transcat_change
, row_number() over(partition by snz_uid, transcat_code order by yr) as years_in_transcat
into #transcat2
from setup

-- and combine information into the final table

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_transcat];

select t.snz_uid
, t.yr
, t.visa_code
, t.lowest_visa_code_to_date
, t.transcat_code
, t.previous_year_transcat_code
, t.transcat_change
, t.years_in_transcat

into [IDI_Sandpit].[dl-MAA2013-16].[TimH_transcat]
from  #transcat2 t
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl1
on (t.visa_code = vl1.visa_code)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl2
on (t.lowest_visa_code_to_date = vl2.visa_code)


-------------------------------------------------------------------------
-- Compress tables and tidy up
---------------------------------------------------------------------------

ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] alter column snz_uid int not null;
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] alter column yr int not null;
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] add constraint pk_id_yr_t primary key (snz_uid,yr);

--(33gb -> 6gb) 