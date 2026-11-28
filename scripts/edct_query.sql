-- Every submission is summed EXCEPT exact sync duplicates.
-- Multiple devices (tablets, clinics, spokes) submit data for the same facility,
-- sex, age group and date, and each submission is a separate count that must be
-- aggregated. (Until Nov 2026 this CTE kept only the latest row per
-- DataElement × Facility × Sex × AgeGroup × CategoryCombo × ReportingDate, which
-- dropped other devices' counts.)
--
-- The only rows removed are exact copies written twice by the sync: identical
-- data element, facility, spoke, clinic (AdditionalOption), sex, age group,
-- category combo, reporting date AND value, saved in the same second
-- (CreatedAt truncated to the second). Rows that differ in any of these, even by
-- a few seconds, are treated as separate submissions and kept.
-- The CTE keeps the name "deduped" so the downstream CTEs are unchanged.
WITH deduped AS (
    SELECT DISTINCT ON (
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        COALESCE("SpokeId", ''),
        COALESCE("AdditionalOption", ''),
        "Sex",
        "AgeGroup",
        "CategoryComboId",
        "ReportingDate",
        "Value",
        date_trunc('second', "CreatedAt")
    )
        "DataElementId",
        "EntryPoint",
        "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "CategoryComboId",
        "ReportingDate",
        "Value"
    FROM public."Addons"
    WHERE ("DataElementId" IN (
        'y1C9SlSiZhQ',  -- DR POST-RESP - PHYSICAL and/or EMOTIONAL Violence_v22
        'uXsX7BTOuPa',  -- DR POST-RESP - Sexual Violence_v22
        'U3buuLpx4pV',  -- TB (separate)
        'W47dKBCOu3Q',  -- TB (separate)
        'U1u8KRnRN3o',  -- New OPD Attendance
        'unXz0P5Fyad',  -- HIV Risk Screened (Facility)
        'wQAwmcMTaBw',  -- HIV Risk Screened (Community)
        'sGypnO741EM',  -- HIV Test Eligible (Facility)
        'x6yYzcbQrSu',  -- HIV Test Eligible (Community)
        'mC5eo9Ouku0'   -- ANC1 Attendees (PMTCT)
    )
    -- All data elements under these entry points (Section is unique per element)
    OR "EntryPoint" IN ('EWS', 'NHMIS', 'NHMIS Addendum'))
    AND "ReportingDate" >= $1
    AND "ReportingDate" <= $2
),
violence_combined AS (
    SELECT
        CASE "DataElementId"
            WHEN 'y1C9SlSiZhQ' THEN 'DR POST-RESP - PHYSICAL and/or EMOTIONAL Violence_v22'
            WHEN 'uXsX7BTOuPa' THEN 'DR POST-RESP - Sexual Violence_v22'
        END      AS "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "DataElementId" IN ('y1C9SlSiZhQ', 'uXsX7BTOuPa')
    GROUP BY
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
),
tb_separate AS (
    SELECT
        "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "DataElementId" IN ('U3buuLpx4pV', 'W47dKBCOu3Q')
    GROUP BY
        "Section",
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
),
new_opd_attendance AS (
    SELECT
        'New OPD Attendance' AS "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "DataElementId" = 'U1u8KRnRN3o'
    GROUP BY
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
),
hiv_risk_screened_facility AS (
    SELECT
        'HIV Risk Screened (Facility)' AS "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "DataElementId" = 'unXz0P5Fyad'
    GROUP BY
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
),
hiv_risk_screened_community AS (
    SELECT
        'HIV Risk Screened (Community)' AS "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "DataElementId" = 'wQAwmcMTaBw'
    GROUP BY
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
),
hiv_test_eligible_facility AS (
    SELECT
        'HIV Test Eligible (Facility)' AS "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "DataElementId" = 'sGypnO741EM'
    GROUP BY
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
),
hiv_test_eligible_community AS (
    SELECT
        'HIV Test Eligible (Community)' AS "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "DataElementId" = 'x6yYzcbQrSu'
    GROUP BY
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
),
anc1_attendees AS (
    SELECT
        'ANC1 Attendees (PMTCT)' AS "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "DataElementId" = 'mC5eo9Ouku0'
    GROUP BY
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
),
ews_nhmis AS (
    SELECT
        "Section",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        SUM("Value") AS "Value",
        "DataElementId",
        "ReportingDate"
    FROM deduped
    WHERE "EntryPoint" IN ('EWS', 'NHMIS', 'NHMIS Addendum')
    GROUP BY
        "Section",
        "DataElementId",
        "State",
        "Facility",
        "Datim",
        "Sex",
        "AgeGroup",
        "ReportingDate"
)
SELECT * FROM violence_combined
UNION ALL
SELECT * FROM tb_separate
UNION ALL
SELECT * FROM new_opd_attendance
UNION ALL
SELECT * FROM hiv_risk_screened_facility
UNION ALL
SELECT * FROM hiv_risk_screened_community
UNION ALL
SELECT * FROM hiv_test_eligible_facility
UNION ALL
SELECT * FROM hiv_test_eligible_community
UNION ALL
SELECT * FROM anc1_attendees
UNION ALL
SELECT * FROM ews_nhmis
ORDER BY
    "ReportingDate" DESC,
    "State",
    "Facility",
    "Datim",
    "Section",
    "Sex",
    "AgeGroup";
