-- 1. Справочник лабораторных показателей
CREATE TABLE d_labitems (
    row_id INT PRIMARY KEY,
    itemid INT UNIQUE NOT NULL,
    label VARCHAR(255),
    fluid VARCHAR(100),
    category VARCHAR(100),
    loinc_code VARCHAR(50)
);

-- 2. Таблица пациентов
CREATE TABLE patients (
    row_id INT PRIMARY KEY,
    subject_id INT UNIQUE NOT NULL,
    gender VARCHAR(10),
    dob TIMESTAMP,
    dod TIMESTAMP,
    dod_hosp TIMESTAMP,
    dod_ssn TIMESTAMP,
    expire_flag INT
);

-- 3. Таблица госпитализаций
CREATE TABLE admissions (
    row_id INT PRIMARY KEY,
    subject_id INT NOT NULL REFERENCES patients(subject_id),
    hadm_id INT UNIQUE NOT NULL,
    admittime TIMESTAMP,
    dischtime TIMESTAMP,
    deathtime TIMESTAMP,
    admission_type VARCHAR(50),
    admission_location VARCHAR(100),
    discharge_location VARCHAR(100),
    insurance VARCHAR(50),
    language VARCHAR(20),
    religion VARCHAR(50),
    marital_status VARCHAR(50),
    ethnicity VARCHAR(100),
    edregtime TIMESTAMP,
    edouttime TIMESTAMP,
    diagnosis TEXT,
    hospital_expire_flag INT,
    has_chartevents_data INT
);

-- 4. Таблица результатов лабораторных анализов
CREATE TABLE labevents (
    row_id INT PRIMARY KEY,
    subject_id INT NOT NULL REFERENCES patients(subject_id),
    hadm_id INT REFERENCES admissions(hadm_id),
    itemid INT NOT NULL REFERENCES d_labitems(itemid),
    charttime TIMESTAMP,
    value VARCHAR(255),
    valuenum DOUBLE PRECISION,
    valueuom VARCHAR(50),
    flag VARCHAR(50)
);