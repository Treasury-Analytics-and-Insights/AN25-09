/*---------------------------------------------------------------------------

Name: 1. Presence and residence

Purpose: This script creates the core data table needed to support the Treasury project 'Fiscal Implications of Transnationalism' 
as part of the 2025 Long-Term Fiscal Statement

This initial script creates the basic structure and populates it with demographic information. 
It then defines whether each person is present in NZ or not each year, and if so whether they are resident according to different criteria.

Developer: Tim Hughes

Review: Sarah Crichton

Dependencies: None for this script, but later scripts rely on the migration spells module

Intermediate outputs:

[IDI_Sandpit].[dl-MAA2013-16].[TimH_base]
- one row per person-year combination
- time-variant demographic information

[IDI_Sandpit].[dl-MAA2013-16].[TimH_tax]
- the amount of tax paid each year by each person

[IDI_Sandpit].[dl-MAA2013-16].[TimH_activity]
- flags for administrative activity in each year for each person

Main Outputs:

[IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics]
- time-invariant demographic information
- one row per person to save space

[IDI_Sandpit].[dl-MAA2013-16].[TimH_NZpresence]
- defines whether each person is present in the country each year according to various business rules

[IDI_Sandpit].[dl-MAA2013-16].[TimH_NZresidence]
- defines whether each person is resident in the country each year according to various business rules


---------------------------------------------------------------------------*/

Use IDI_Clean_202506

/*---------------------------------------------------------------------------
Create basic structure - one row per person-year combination for all people on spine 
(or to visit with NZ or Australian passport) and years 1999-2024, 
then add demographic information 
---------------------------------------------------------------------------*/

drop table if exists #IDs

select distinct snz_uid
into #IDs
from 
	(
	select distinct snz_uid from data.personal_detail where snz_spine_ind =1 and snz_person_ind = 1
	union
	select distinct snz_uid from dol_clean.movements where dol_mov_nationality_code in ('NZ','AU')
	--adding in non-spine NZers and Australians as these people have rights to stay indefinitely even if they haven't exercised them yet 
	) setup

drop table if exists #years

select distinct year(pos_applied_date) as yr 
into #years
from data.person_overseas_spell 
where year(pos_applied_date) >=1999 and year(pos_applied_date) <=2024


--now populate demographics table with time-invariant characteristics

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics];

-- setup table deals with a small number of duplicate rows in the raw data

with dia_births as
	(
	select distinct snz_uid
	, max(dia_bir_citz_status_ind) as dia_bir_citz_status_ind
	, max(dia_bir_birth_year_nbr) as dia_birth_yr
	from dia_clean.births
	group by snz_uid
	)

select 
i.snz_uid
, case	when snz_sex_gender_code = 1 then 1 
		else 0 end as male
, snz_birth_year_nbr as birth_yr
, snz_deceased_year_nbr as deceased_yr
, snz_spine_ind
, snz_ethnicity_grp1_nbr as Euro
, snz_ethnicity_grp2_nbr as Maori
, snz_ethnicity_grp3_nbr as Pacific
, snz_ethnicity_grp4_nbr as Asian
, snz_ethnicity_grp5_nbr as MELAA
, snz_ethnicity_grp6_nbr as Other_eth
, case when 
	(snz_ethnicity_grp1_nbr=0 
	and snz_ethnicity_grp2_nbr=0 
	and snz_ethnicity_grp3_nbr = 0 
	and snz_ethnicity_grp4_nbr = 0
	and snz_ethnicity_grp5_nbr = 0
	and snz_ethnicity_grp6_nbr = 0)
	then 1 else 0 end as Unk_eth
, case	when d.snz_uid is not null then 1 
		else 0 end as born_in_NZ
, case	when dia_birth_yr < 2006 then 1
		when dia_bir_citz_status_ind = 'Y' then 1 
		else 0 end as birth_citizen
-- citizenship was granted automatically to people born in NZ prior to 2006, is flagged up in the data subsequent to that

into [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics]
from #ids i
left join data.personal_detail pd
on i.snz_uid = pd.snz_uid
left join dia_births d
on i.snz_uid = d.snz_uid;

ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] add constraint pk_ID_d primary key (snz_uid);
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_base];

create table [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] 
	(
	snz_uid int not null
	, yr int not null
	, not_yet_born bit null
	, deceased bit null
	, age int null
	, hst_qual int null
	, apc_resident bit null
	constraint pk_yr_ID_b primary key (snz_uid,yr)
	)

insert into [IDI_Sandpit].[dl-MAA2013-16].[TimH_base]

select 
b.snz_uid
, b.yr
, case when birth_yr>yr then 1 else 0 end as not_yet_born
, case when deceased_yr<=yr then 1 else 0 end as deceased
, case when birth_yr is null then null
		when yr>deceased_yr then null
		when birth_yr>yr then null
		else yr-birth_yr 
		end as age
,	(select max(apc_hst_qual_code) 
			from data.apc_time_series apc 
			where b.snz_uid = apc.snz_uid 
			and b.yr >= apc.apc_ref_year_nbr
	) as hst_qual
--, case when exists (select 1 from data.snz_res_pop erp where b.snz_uid = erp.snz_uid and b.yr = year(srp_ref_date)) then 1 else 0 end as ERP_resident
, case when exists (select 1 from data.apc_time_series apc where b.snz_uid = apc.snz_uid and b.yr = apc.apc_ref_year_nbr) then 1 else 0 end as APC_resident

from (select snz_uid, yr from #years cross join #ids) b
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] d
on b.snz_uid = d.snz_uid
order by snz_uid, yr;

ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);

drop table if exists #years
drop table if exists #IDs

---------------------------------------------------------------------------
--now start to build up administrative activity history by retrieving income information/tax activity flag
---------------------------------------------------------------------------

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_tax]

create table [IDI_Sandpit].[dl-MAA2013-16].[TimH_tax] 
	(
	snz_uid int not null
	, yr int not null
	, gov_inc decimal(15,2) null
	, non_gov_inc decimal (15,2) null
	, tax_presence_flag bit null
	constraint pk_yr_ID_t primary key (snz_uid,yr)
	)

insert into [IDI_Sandpit].[dl-MAA2013-16].[TimH_tax]
select
b.snz_uid
, b.yr

-- treat benefits, ACC payments, pensions, paid parental leave and student allowance as government income
,	inc_cal_yr_sum_BEN_tot_amt
	+ inc_cal_yr_sum_ACC_tot_amt
	+ inc_cal_yr_sum_PEN_tot_amt
	+ inc_cal_yr_sum_PPL_tot_amt
	+ inc_cal_yr_sum_STU_tot_amt
	as gov_inc
-- treat wages and salaries, company director/shareholder, partner and sole trader income as non-government income
,	inc_cal_yr_sum_WAS_tot_amt
	+ inc_cal_yr_sum_C01_tot_amt
	+ inc_cal_yr_sum_C02_tot_amt
	+ inc_cal_yr_sum_P01_tot_amt
	+ inc_cal_yr_sum_P02_tot_amt
	+ inc_cal_yr_sum_S01_tot_amt
	+ inc_cal_yr_sum_S02_tot_amt
	+ inc_cal_yr_sum_WHP_tot_amt
	as non_gov_inc
-- derive flag for presence in NZ based on tax payment, excluding ACC, PEN, STU, and WHP as per stats NZ approach to APC, as these tax types can be paid by people offshore
, case	when inc_cal_yr_sum_WAS_tot_amt is not null and inc_cal_yr_sum_WAS_tot_amt > 0 then 1
		when inc_cal_yr_sum_BEN_tot_amt is not null and inc_cal_yr_sum_BEN_tot_amt > 0 then 1
		when inc_cal_yr_sum_PPL_tot_amt is not null and inc_cal_yr_sum_PPL_tot_amt > 0 then 1
		when inc_cal_yr_sum_C01_tot_amt is not null and inc_cal_yr_sum_C01_tot_amt > 0 then 1
		when inc_cal_yr_sum_C02_tot_amt is not null and inc_cal_yr_sum_C02_tot_amt > 0 then 1
		when inc_cal_yr_sum_P01_tot_amt is not null and inc_cal_yr_sum_P01_tot_amt > 0 then 1
		when inc_cal_yr_sum_P02_tot_amt is not null and inc_cal_yr_sum_P02_tot_amt > 0 then 1
		when inc_cal_yr_sum_S01_tot_amt is not null and inc_cal_yr_sum_S01_tot_amt > 0 then 1
		when inc_cal_yr_sum_S02_tot_amt is not null and inc_cal_yr_sum_S02_tot_amt > 0 then 1
		else 0
		end as tax_presence_flag


from [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
left join data.income_cal_yr_summary i
on (b.snz_uid = i.snz_uid and b.yr = i.inc_cal_yr_sum_year_nbr)
order by snz_uid, yr;

ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_tax] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);

---------------------------------------------------------------------------
--Retrieve health activity flags
---------------------------------------------------------------------------
drop table if exists #health1;

with setup as 
	(
	select snz_uid 
	, year(moh_bsc_check_date) as bsc_check_yr
	, year(moh_bsc_dental_date) as dental_yr
	, year(moh_bsc_vision_date) as vision_yr
	, year(moh_bsc_vision_date) as hearing_yr
	, year(moh_bsc_general_date) as general_yr
	, year(moh_bsc_imms_date) as imms_yr
	, year(moh_bsc_peds_date) as peds_yr
	, year(moh_bsc_sdqp_date) as sdqp_yr
	, year(moh_bsc_sdqt_date) as sdqt_yr
	from moh_clean.b4sc
	)
select b.snz_uid
, b.yr
, case when exists 
			(select 1 from setup s
			where b.snz_uid = s.snz_uid
			and (b.yr = bsc_check_yr
				or b.yr = dental_yr
				or b.yr = vision_yr
				or b.yr = hearing_yr
				or b.yr = general_yr
				or b.yr = imms_yr
				or b.yr = peds_yr
				or b.yr = sdqp_yr
				or b.yr = sdqt_yr
				)
			) then 1 else 0 end as b4sc

into #health1
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b;

drop table if exists #health2;

with cancer as 
	(select distinct snz_uid
					, moh_can_diag_year_nbr as yr
	from moh_clean.cancer_registrations
	)
	-- coverage from 1999-2021
, labs as
	(select distinct snz_uid
					, year(moh_lab_visit_date) as yr
	from moh_clean.lab_claims
	)
	-- coverage from 2003 to 2020
, nir as
	(select distinct snz_uid
					, year(moh_nir_evt_vaccine_date) as yr
	from moh_clean.nir_event
	)
, nnpac as
	(select distinct snz_uid
					, year(moh_nnp_service_date) as yr
	from moh_clean.nnpac
	)
	-- full coverage 2008-2021
, pharma as
	(select distinct snz_uid
					, year(moh_pha_dispensed_date) as yr
	from moh_clean.pharmaceutical
	)
	--coverage 2005-2021
, pho as
	(select distinct snz_uid
					, year(moh_pho_year_and_quarter_text) as yr
	from moh_clean.pho_enrolment
	)
	--coverage 2004-2019
, nes as
	(select distinct snz_uid
					, year( moh_nes_snapshot_month_date) as yr
	from moh_clean.nes_enrolment
	)
	--coverage 2019-2022 (national enrolment service replaced primary health organisation system at this time)
, primhd as
	(select distinct snz_uid
					, year(moh_mhd_referral_start_date) as yr
	from moh_clean.primhd
	)
	--coverage 2008-2021
, hospital as
	(select distinct snz_uid
					, year(moh_evt_even_date) as yr
	from moh_clean.pub_fund_hosp_discharges_event
	)

select h.snz_uid
, h.yr
, b4sc as b4sc_activity
, case when cancer.snz_uid is not null then 1 else 0 end as cancer_activity
, case when labs.snz_uid is not null then 1 else 0 end as labs_activity
, case when nir.snz_uid is not null then 1 else 0 end as nir_activity
, case when nnpac.snz_uid is not null then 1 else 0 end as nnpac_activity
, case when pharma.snz_uid is not null then 1 else 0 end as pharma_activity
, case when pho.snz_uid is not null then 1 else 0 end as pho_activity
, case when nes.snz_uid is not null then 1 else 0 end as nes_activity
, case when primhd.snz_uid is not null then 1 else 0 end as primhd_activity
, case when hospital.snz_uid is not null then 1 else 0 end as hospital_activity

into #health2
from #health1 h
left join cancer
on (h.snz_uid = cancer.snz_uid and h.yr = cancer.yr)
left join labs
on (h.snz_uid = labs.snz_uid and h.yr=labs.yr)
left join nir
on (h.snz_uid = nir.snz_uid and h.yr = nir.yr)
left join nnpac 
on (h.snz_uid = nnpac.snz_uid and h.yr = nnpac.yr)
left join pharma 
on (h.snz_uid = pharma.snz_uid and h.yr = pharma.yr)
left join pho 
on (h.snz_uid = pho.snz_uid and h.yr = pho.yr)
left join nes
on (h.snz_uid = nes.snz_uid and h.yr = nes.yr)
left join primhd
on (h.snz_uid = primhd.snz_uid and h.yr = primhd.yr)
left join hospital
on (h.snz_uid = hospital.snz_uid and h.yr = hospital.yr)




---------------------------------------------------------------------------
--Retrieve other activity flags
---------------------------------------------------------------------------
drop table if exists #activity;

with acc as
	(select distinct snz_uid
					, year(acc_cla_lodgement_date) as yr 
			from acc_clean.claims
	)
-- coverage back to 1999

, cyf as
	(select distinct snz_uid
					, year(cyf_ine_event_from_datetime) as yr
			from cyf_clean.cyf_intakes_event
	)
-- coverage back to 1999

, dol as
	(select distinct snz_uid
					, year(dol_mov_carrier_datetime) as yr
			from dol_clean.movements
	)
-- coverage back to 1999

, moj as
	(select distinct snz_uid
					, year(moj_chg_charge_laid_date) as yr
			from moj_clean.charges
	)
-- coverage back to 1999

, pol_o as
	(select distinct snz_uid
					, pol_pro_year_nbr as yr
			from pol_clean.pre_count_offenders
	)
-- full coverage back to 2010
, pol_v as
	(select distinct snz_uid
					, pol_prv_year_nbr as yr
			from pol_clean.pre_count_victimisations
	)
-- full coverage to 2015

select 
t.snz_uid
, t.yr
, b4sc_activity
, cancer_activity
, labs_activity
, nir_activity
, nnpac_activity
, pharma_activity
, pho_activity
, nes_activity
, primhd_activity
, hospital_activity
, case when tax_presence_flag = 1 then 1 else 0 end as IR_activity
, case when acc.snz_uid is not null then 1 else 0 end as ACC_activity
, case when cyf.snz_uid is not null then 1 else 0 end as cyf_activity
, case when dol.snz_uid is not null then 1 else 0 end as dol_activity
, case when exists 
			(select 1 from moe_clean.student_enrol se
			where t.snz_uid = se.snz_uid
			and t.yr>=year(se.moe_esi_start_date)
			and t.yr<=year(se.moe_esi_start_date)+8
			and (se.moe_esi_end_date is null
				or t.yr<=year(se.moe_esi_end_date)
				)
			)
			then 1 else 0 end as school_activity
-- coverage back to 2006
, case when moj.snz_uid is not null then 1 else 0 end as moj_activity
, case when exists
			(select 1 from msd_clean.msd_spell ms
			where t.snz_uid = ms.snz_uid
			and t.yr >= year(ms.msd_spel_spell_start_date)
			and t.yr <= year(ms.msd_spel_spell_end_date)
			) 
		then 1
		when exists
			(select 1 from msd_clean.msd_child mc
			where t.snz_uid = mc.snz_uid
			and t.yr >= year(mc.msd_chld_child_from_date)
			and t.yr <= year(mc.msd_chld_child_to_date)
			) 
		then 1
		when exists	
			(select 1 from msd_clean.msd_partner mp
			where t.snz_uid = mp.snz_uid
			and t.yr >= year(mp.msd_ptnr_ptnr_from_date)
			and t.yr <= year(mp.msd_ptnr_ptnr_to_date)
			) 
		then 1
		else 0 end as MSD_activity
-- coverage back to 1999
, case when pol_o.snz_uid is not null then 1 else 0 end as pol_o_activity
, case when pol_v.snz_uid is not null then 1 else 0 end as pol_v_activity

into #activity
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_tax] t
left join #health2 h2
on (t.snz_uid = h2.snz_uid and t.yr = h2.yr)
left join acc
on (t.snz_uid = acc.snz_uid and t.yr = acc.yr)
left join cyf
on (t.snz_uid = cyf.snz_uid and t.yr=cyf.yr)
left join moj
on (t.snz_uid = moj.snz_uid and t.yr = moj.yr)
left join pol_o
on (t.snz_uid = pol_o.snz_uid and t.yr=pol_o.yr)
left join pol_v
on (t.snz_uid = pol_v.snz_uid and t.yr=pol_v.yr)
left join dol
on (t.snz_uid = dol.snz_uid and t.yr = dol.yr)


-- now summarise activity and attach to base structure

drop table if exists #activity_summary

select a.*
, case when IR_activity = 1 then 1
	when ACC_activity = 1 then 1
	when cyf_activity = 1 then 1
	when school_activity = 1 then 1
	when moj_activity = 1 then 1
	when msd_activity = 1 then 1
	when pol_o_activity = 1 then 1
	when pol_v_activity = 1 then 1
	when b4sc_activity = 1 then 1
	when cancer_activity = 1 then 1
	when labs_activity = 1 then 1
	when nir_activity = 1 then 1
	when nnpac_activity = 1 then 1
	when pharma_activity = 1 then 1
	when pho_activity = 1 then 1
	when nes_activity = 1 then 1
	when primhd_activity = 1 then 1
	when hospital_activity = 1 then 1
	else 0
	end as any_activity
, case when IR_activity = 1 then 1
	when ACC_activity = 1 then 1
	when cyf_activity = 1 then 1
	when dol_activity = 1 then 1
	when school_activity = 1 then 1
	when moj_activity = 1 then 1
	when msd_activity = 1 then 1
	when pol_o_activity = 1 then 1
	when pol_v_activity = 1 then 1
	when b4sc_activity = 1 then 1
	when cancer_activity = 1 then 1
	when labs_activity = 1 then 1
	when nir_activity = 1 then 1
	when nnpac_activity = 1 then 1
	when pharma_activity = 1 then 1
	when pho_activity = 1 then 1
	when nes_activity = 1 then 1
	when primhd_activity = 1 then 1
	when hospital_activity = 1 then 1
	else 0
	end as any_activity_or_border_crossing
, dol_activity as border_crossing

, IR_activity
	+ ACC_activity
	+ cyf_activity
	+ school_activity
	+ moj_activity
	+ msd_activity
	+ pol_o_activity
	+ pol_v_activity
	+ b4sc_activity
	+ cancer_activity
	+ labs_activity
	+ nir_activity
	+ nnpac_activity
	+ pharma_activity
	+ pho_activity
	+ nes_activity
	+ primhd_activity
	+ hospital_activity as total_activities

into #activity_summary
from #activity a

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_activity];
with setup_prior as
	(select a.snz_uid
	, a.yr
	, max(a1.yr) as last_activity_year
	, sum(a1.any_activity) as prior_activity_years
	from #activity_summary a
	left join #activity_summary a1
	on (a.snz_uid=a1.snz_uid and a.yr>a1.yr)
	where a1.any_activity = 1
	group by a.snz_uid,a.yr
	) 
, setup_posterior as
	(select a.snz_uid
	, a.yr
	, min(a2.yr) as next_activity_year
	, sum(a2.any_activity) as subsequent_activity_years
	from #activity_summary a
	left join #activity_summary a2
	on (a.snz_uid=a2.snz_uid and a.yr<a2.yr)
	where a2.any_activity = 1
	group by a.snz_uid,a.yr
	) 
, setup_prior2 as
	(select a.snz_uid
	, a.yr
	, max(a3.yr) as last_activity_or_crossing_year
		from #activity_summary a
	left join #activity_summary a3
	on (a.snz_uid=a3.snz_uid and a.yr>a3.yr)
	where a3.any_activity_or_border_crossing = 1
	group by a.snz_uid,a.yr
	) 
, setup_posterior2 as
	(select a.snz_uid
	, a.yr
	, min(a4.yr) as next_activity_or_crossing_year
		from #activity_summary a
	left join #activity_summary a4
	on (a.snz_uid=a4.snz_uid and a.yr<a4.yr)
	where a4.any_activity_or_border_crossing = 1
	group by a.snz_uid,a.yr
	) 
, setup_prior3 as
	(select a.snz_uid
	, a.yr
	, max(a5.yr) as last_crossing_year
		from #activity_summary a
	left join #activity_summary a5
	on (a.snz_uid=a5.snz_uid and a.yr>a5.yr)
	where a5.border_crossing = 1
	group by a.snz_uid,a.yr
	)

select a.*
, last_activity_year
, next_activity_year
, prior_activity_years
, subsequent_activity_years
, a.yr-last_activity_year as years_since_activity
, next_activity_year-a.yr as years_till_activity
, a.yr-last_activity_or_crossing_year as years_since_activity_or_crossing
, next_activity_or_crossing_year-a.yr as years_till_activity_or_crossing
, a.yr-last_crossing_year as years_since_crossing

into [IDI_Sandpit].[dl-MAA2013-16].[TimH_activity]
from #activity_summary a
left join setup_prior
on (a.snz_uid = setup_prior.snz_uid and a.yr = setup_prior.yr)
left join setup_posterior
on (a.snz_uid = setup_posterior.snz_uid and a.yr = setup_posterior.yr)
left join setup_prior2
on (a.snz_uid = setup_prior2.snz_uid and a.yr = setup_prior2.yr)
left join setup_posterior2
on (a.snz_uid = setup_posterior2.snz_uid and a.yr = setup_posterior2.yr)
left join setup_prior3
on (a.snz_uid = setup_prior3.snz_uid and a.yr = setup_prior3.yr)

order by snz_uid, yr;

ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] alter column snz_uid int not null;
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] alter column yr int not null;
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity] add constraint pk_ID_yr_a primary key (snz_uid,yr);

drop table if exists #health1;
drop table if exists #health2;
drop table if exists #activity;
drop table if exists #activity_summary;


---------------------------------------------------------------------------
--populate structure with flags for movement spells and days in NZ
---------------------------------------------------------------------------

drop table if exists #departures;

select distinct snz_uid
, 1 as departure_flag
, year(pos_applied_date) as departure_yr
into #departures
from data.person_overseas_spell

drop table if exists #arrivals

select distinct snz_uid
, 1 as arrival_flag
, year(pos_ceased_date) as arrival_yr
into #arrivals
from data.person_overseas_spell

drop table if exists #full_year_pos

select distinct b.snz_uid
, b.yr
, 1 as full_year_pos
into #full_year_pos
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
join data.person_overseas_spell p
on b.snz_uid = p.snz_uid
and year(pos_applied_date) < b.yr
and year(pos_ceased_date) > b.yr

drop table if exists #ever_movements

select distinct snz_uid, 1 as ever_movement
into #ever_movements
from dol_clean.movements

drop table if exists #ever_activity

select distinct snz_uid, max(any_activity) as ever_activity
into #ever_activity
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_activity]
group by snz_uid

drop table if exists #first_arrival

select snz_uid
, min(pos_ceased_date) as first_arrival_date
into #first_arrival
from data.person_overseas_spell
group by snz_uid

drop table if exists #first_departure

select snz_uid, min(pos_applied_date) as first_departure_date
into #first_departure
from data.person_overseas_spell
where year(pos_applied_date) >1900
group by snz_uid


drop table if exists #last_departure

select snz_uid, max(departure_yr) as last_departure_yr
into #last_departure
from #departures
group by snz_uid

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_movements]

select 
b.snz_uid
, b.yr
, ever_movement
, ever_activity
, year(first_arrival_date) as first_arrival_yr
, year(first_departure_date) as first_departure_yr
, last_departure_yr
,	case when departure_flag = 1 then 1
	else 0 
	end as departure_in_year
,	case when arrival_flag = 1 then 1
	else 0 
	end as arrival_in_year
,	case when full_year_pos = 1 
	then 1
-- people with no evidence of ever having been in NZ treated as overseas all year - will primarily be NZ-born who left before electronic records start and never came back
	when ever_movement is null 
		and ever_activity = 0
		and (born_in_nz = 0 or birth_yr <1999)
		and deceased_yr is null
	then 1
--people who first arrive in a later year without first departing treated as overseas all year
	when year(first_arrival_date) > b.yr
		and first_arrival_date < first_departure_date
		and deceased_yr is null
	then 1
	else 0 
	end as overseas_all_year
, case when full_year_pos = 0
		and ever_movement is null
		and ever_activity = 0
		and (born_in_nz = 0 or birth_yr <1999)
		and deceased_yr is null
		then 1
		else 0 end as never_NZ

into [IDI_Sandpit].[dl-MAA2013-16].[TimH_movements]
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
left join #departures d
on (b.snz_uid = d.snz_uid) and (b.yr = d.departure_yr)
left join #arrivals a
on (b.snz_uid = a.snz_uid) and (b.yr = a.arrival_yr)
left join #full_year_pos f
on (b.snz_uid = f.snz_uid) and (b.yr = f.yr)
left join #ever_movements m
on (b.snz_uid = m.snz_uid)
left join #ever_activity ea
on (b.snz_uid = ea.snz_uid)
left join #first_arrival fa
on (b.snz_uid = fa.snz_uid)
left join #first_departure fd
on (b.snz_uid = fd.snz_uid)
left join #last_departure ld
on (b.snz_uid = ld.snz_uid)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] g
on (b.snz_uid = g.snz_uid)

order by snz_uid, yr;

ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_movements] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_movements] alter column snz_uid int not null
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_movements] alter column yr int not null
ALTER TABLE [IDI_Sandpit].[DL-MAA2013-16].[TimH_movements] add constraint pk_ID_yr_m primary key (snz_uid,yr);

drop table if exists #arrivals
drop table if exists #ever_activity
drop table if exists #first_arrival
drop table if exists #first_departure
drop table if exists #ever_movements 
drop table if exists #departures
drop table if exists #full_year_pos
drop table if exists #last_departure

---------------------------------------------------------------------------
--generate year_spell summaries (for spells shorter than a year, or beginning or ending in a year)
---------------------------------------------------------------------------

drop table if exists #year_spell

select snz_uid
, pos_applied_date
, pos_ceased_date
, year(pos_applied_date) as start_year
, year(pos_ceased_date) as end_year
into #year_spell
from data.person_overseas_spell
where 1=2

insert into #year_spell
select 
snz_uid
, pos_applied_date
, pos_ceased_date
, year(pos_applied_date) as start_year
, year(pos_ceased_date) as end_year
from data.person_overseas_spell 

drop table if exists #start_year

-- all spells that start in a year, including those that end in the same year

select 
ys.*
, case	when start_year=end_year then datediff(day,pos_applied_date,pos_ceased_date)
		else datediff(day,pos_applied_date,datefromparts(start_year, 12, 31))
		end as year_spell_days

into #start_year
from #year_spell ys

drop table if exists #end_year
-- all spells that end in a year, excluding those that start in the same year

select 
ys.*
, datediff(day,datefromparts(end_year,1,1),pos_ceased_date) as year_spell_days

into #end_year
from #year_spell ys
where start_year<>end_year

--tot up for each person-year 

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_start_year_sum]

select snz_uid, 
start_year as yr, 
sum(year_spell_days) as start_year_spell_days

into [IDI_Sandpit].[dl-MAA2013-16].[TimH_start_year_sum]
from #start_year sy

group by snz_uid, start_year

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_end_year_sum]

select snz_uid, 
end_year as yr, 
sum(year_spell_days) as end_year_spell_days

into [IDI_Sandpit].[dl-MAA2013-16].[TimH_end_year_sum]
from #end_year

group by snz_uid, end_year

drop table #year_spell
drop table #start_year
drop table #end_year


---------------------------------------------------------------------------
--populate core structure with days in NZ
---------------------------------------------------------------------------


drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZdays]

create table [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZdays]
	(
	snz_uid int not null
	, yr int not null
	, provisional_days_NZ int null
	constraint pk_id_yr_days primary key (snz_uid,yr)
	)

insert into [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZdays]
select m.snz_uid
, m.yr
,case 
	when not_yet_born = 1 then 0
	when deceased = 1 then 0
	when overseas_all_year=1 then 0
	when overseas_all_year=0 and departure_in_year=0 and arrival_in_year =0 then days_in_year
	when start_year_spell_days is null then days_in_year - end_year_spell_days
	when end_year_spell_days is null then days_in_year - start_year_spell_days
	else days_in_year - start_year_spell_days - end_year_spell_days					
	end as provisional_days_NZ
/*
it is provisional days because this logic will assign some people as being in NZ 365 days in a year who actually aren't in NZ at all 
these people are excluded in a later step
*/

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_movements] m
on (b.snz_uid = m.snz_uid and b.yr = m.yr)
left join 
	(select distinct yr
	, datediff(day,datefromparts(b.yr,1,1),datefromparts(b.yr,12,31))+1 as days_in_year
	from [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
	) setup
on (b.yr=setup.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_start_year_sum] s
on (b.snz_uid=s.snz_uid and b.yr = s.yr)
left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_end_year_sum] e
on (b.snz_uid=e.snz_uid and b.yr = e.yr)
order by snz_uid, yr

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_start_year_sum]
drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_end_year_sum]

ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZdays] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);
---------------------------------------------------------------------------
-- Now generate final table that summarises NZ presence
---------------------------------------------------------------------------

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence];

with setup as
	(
	select b.snz_uid
	, b.yr
	, d.provisional_days_nz
	, case	when arrival_in_year = 1 
				or departure_in_year = 1 
			then 1 else 0 end as border_inclusion
	, case	when any_activity = 1 
			then 1 else 0 end as activity_inclusion
	, case when age<5 
				and born_in_nz = 1
				and provisional_days_nz>0
			then 1 else 0 end as preschooler_inclusion
	, case	when years_since_activity <=2
				and provisional_days_nz>0
			then 1 else 0 end as prior_activity_inclusion
	, case	when years_since_crossing <=2
				and provisional_days_nz>0
				--and snz_spine_ind = 1
			then 1 else 0 end as prior_arrival_inclusion
	, case	when provisional_days_nz>0
				and	next_activity_year is not null
				and next_activity_year <= 2008
				and b.yr <=2007
			then 1 else 0 end as future_activity_inclusion	
	, case when deceased = 1 
				or not_yet_born = 1 
			then 1 else 0 end as non_living_exclusion
	, case	when age >110 
				and provisional_days_nz>0
			then 1 else 0 end as old_age_exclusion
	from [IDI_Sandpit].[dl-MAA2013-16].[TimH_base] b
	left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_activity] a
	on (b.snz_uid = a.snz_uid and b.yr = a.yr)
	left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_movements] m
	on (b.snz_uid = m.snz_uid and b.yr = m.yr)
	left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZdays] d
	on (b.snz_uid = d.snz_uid and b.yr = d.yr)
	left join [IDI_Sandpit].[dl-MAA2013-16].[TimH_demographics] g
	on (b.snz_uid = g.snz_uid)
	)

select setup.*
, case  when provisional_days_nz = 0 then 0
		when non_living_exclusion = 1 then 0
		when old_age_exclusion = 1 then 0
		when border_inclusion = 1 then 1
		when activity_inclusion = 1 then 1
		when prior_arrival_inclusion = 1 then 1
		when preschooler_inclusion = 1 then 1
		when prior_activity_inclusion = 1 then 1
		when future_activity_inclusion = 1 then 1
	else 0
	end as NZ_presence
, case  when provisional_days_nz = 0 then 0
		when non_living_exclusion = 1 then 0
		when old_age_exclusion = 1 then 0
		when (border_inclusion = 0
				and activity_inclusion = 0
				and prior_arrival_inclusion = 0
				and preschooler_inclusion = 0
				and prior_activity_inclusion = 0
				and future_activity_inclusion = 0
				) then 0
	else provisional_days_NZ
	end as days_NZ

, border_inclusion
	+ activity_inclusion
	+ prior_arrival_inclusion
	+ preschooler_inclusion
	+ prior_activity_inclusion
	as inclusion_count

, case	when provisional_days_nz = 0 then 0 --'Not present'
		when non_living_exclusion = 1 then 0 -- 'Not present'
		when old_age_exclusion = 1 then 0 -- 'Not present'
		when border_inclusion = 1 then 1 -- 'Border crossing'
		when activity_inclusion = 1 then 2 -- 'Activity'
		when prior_arrival_inclusion = 1 then 3 -- 'Prior arrival'
		when preschooler_inclusion = 1 then 4 -- 'NZ born, under 5'
		when prior_activity_inclusion = 1 then 5 -- 'Prior activity'
		when future_activity_inclusion = 1 then 6 -- 'Future activity etc'
		else 0 -- 'Not present'
		end as presence_code

into [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence]
from setup
order by snz_uid, yr;

ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);
ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] alter column snz_uid int not null;
ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] alter column yr int not null;
ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] add constraint pk_id_yr_p primary key (snz_uid,yr);

-- create lookup table for presence_reason

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_presence_lookup];

create table [IDI_Sandpit].[DL-MAA2013-16].[TimH_presence_lookup]
	(
	presence_code int not null
	, presence_reason nvarchar(99) not null
	);

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_presence_lookup] (presence_code, presence_reason)
values (0, 'Not present')
, (1, 'Border crossing')
, (2, 'Activity')
, (3, 'Prior arrival')
, (4, 'NZ born, under 5')
, (5, 'Prior activity')
, (6, 'Future activity etc');


-------------------------------------------------------------------------
-- Define residence as a subset of those present
---------------------------------------------------------------------------

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence_temp];

select 
snz_uid
, yr
, nz_presence
, case when days_NZ >=183 then 1 else 0 end as 'six_twelve'
, case when days_NZ >= 274 then 1 else 0 end as 'nine_twelve'
, case when (prior_year_days_NZ+days_NZ) >=365 then 1 else 0 end as 'twelve_24_prior'
, case when (next_year_days_NZ+days_NZ) >=365 then 1 else 0 end as 'twelve_24_sub'
, case when (next_year_days_NZ+prior_year_days_NZ+days_NZ) >=548 then 1 else 0 end as 'eighteen_36'
, case when (next_year_days_NZ+prior_year_days_NZ+days_NZ) >=730 then 1 else 0 end as 'twentyfour_36'

into [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence_temp]
from 
	(
	select snz_uid
	, yr
	, nz_presence
	, days_NZ
	, lead(days_NZ,1,null) over(partition by snz_uid order by yr) as next_year_days_NZ
	, lag(days_NZ,1,null) over (partition by snz_uid order by yr) as prior_year_days_NZ
	from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_presence] p
	) setup
order by snz_uid,yr
;

-- And attach information about officially defined residence (12/16 definition)

drop table if exists #journeys

select snz_uid
		, year(cus_jou_actual_date) as yr
		, cus_jou_direction_code as arr_dep
		, cus_ltm_final_long_term_mig_ind as LTM_flag
		, cus_ltm_res_status_before_code as res_prior_flag
		, cus_ltm_res_status_after_code as res_after_flag
		, row_number() over (partition by snz_uid order by cus_jou_actual_date asc) as journey_number
into #journeys
from cus_clean.journey

drop table if exists #last_ltm_arrival

select r.snz_uid
, r.yr
, max(journey_number) as last_yr_arrival

into #last_LTM_arrival
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence_temp] r
left join #journeys j
on (r.snz_uid = j.snz_uid and r.yr >= j.yr)
where arr_dep = 'A'
and res_after_flag = 1
group by r.snz_uid, r.yr

drop table if exists #last_ltm_departure

select r.snz_uid
, r.yr
, max(journey_number) as last_yr_depart

into #last_LTM_departure
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence_temp] r
left join #journeys j
on (r.snz_uid = j.snz_uid and r.yr >= j.yr)
where arr_dep = 'D'
and res_after_flag = 0
group by r.snz_uid, r.yr

drop table if exists #12_16

select r.snz_uid
, r.yr
, case	when	nz_presence=1
				and exists
				(select 1 from #journeys j
				where r.snz_uid = j.snz_uid
				and r.yr = j.yr
				and		(ltm_flag = 1
						or res_prior_flag = 1
						or res_after_flag =1
						)
				)
				then 1
	
		when	nz_presence = 1
				and last_yr_arrival > last_yr_depart
				then 1
		when	nz_presence = 1
				and last_yr_depart is null 
				and last_yr_arrival is not null
				then 1 
		when	nine_twelve = 1 
				and last_yr_arrival is null 
				and last_yr_depart is null 
				then 1
		else 0 end
		as twelve_sixteen_resident

into #12_16

from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence_temp] r
left join #last_LTM_arrival a
on (r.snz_uid = a.snz_uid and r.yr = a.yr)
left join #last_LTM_departure d
on (r.snz_uid = d.snz_uid and r.yr = d.yr)
order by r.yr

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence]

select r.*
, twelve_sixteen_resident
into [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence]
from [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence_temp] r
left join #12_16 t
on (r.snz_uid = t.snz_uid and r.yr=t.yr)

drop table if exists [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence_temp]


ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE);
ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] alter column snz_uid int not null;
ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] alter column yr int not null;
ALTER TABLE [IDI_Sandpit].[dl-MAA2013-16].[TimH_NZ_residence] add constraint pk_id_yr_r primary key (snz_uid,yr);

-------------------------------------------------------------------------
-- Tidy up
---------------------------------------------------------------------------

/*

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZdays];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_start_year_sum];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_end_year_sum];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_base];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_activity];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_202303_migration_spells];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_202303_spell_moves];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_202303_spell_visas];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_end_year_visitor_sum];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_start_year_visitor_sum];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_movements];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_nz_presence];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_nz_residence];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas3];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_visitor_summary];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_tax];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_visitor_base];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_visitor_base2];

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_visitor_final];

*/