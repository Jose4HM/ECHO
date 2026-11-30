# ECHO: MATLAB modular software for contactless respiratory-rate and heart-rate

ECHO (Experimental Continuous-Wave Human Observation) is a MATLAB package for contactless respiratory-rate (RR) and heart-rate (HR) estimation using software-defined radio (SDR)-based
continuous-wave radar. It integrates low-IF downconversion, residual frequency-offset compensation,
dynamic I/Q centering, phase processing, and confidence-based estimation. Evaluated on 70 recordings from eight resting participants, ECHO produced valid RR and HR estimates in 85.7% and 90.0%
of recordings, respectively. On common valid subsets, it reduced RR mean absolute error (MAE) by
44.9% and root mean square error (RMSE) by 68.7% versus conventional arctangent demodulation.
HR showed a smaller MAE reduction but a higher RMSE. Raw I/Q data and intermediate outputs
support reproducible offline analysis.

## Requerimentes

- Matlab R2026a
- MATLAB Signal Processing Toolbox
- bladeRF firmware 2.6.0-git-09c82087
- blad FPGA image 0.16.0 or later
- libbladeRF 2.6.0 or later.

You can find windows installer here

Instalation tutorial and binding to Matlab here

## Instalation

For blade A4x, folow steps at its oficial github wiki or follow instruction for Windows

### Download required files

#### Download the repository

Download this repository as a ZIP file or make a git clone:

```bash
git clone https://github.com/Jose4HM/ECHO.git
```

#### Download mat file

MAT (.mat) files can be downloaded from [OSF repositorie](https://osf.io/sdm5b/files/osfstorage) in dataset folder. This is because total size of .mat files are around 16.4 GB. Place them in data folder.

## Organization

Once you have downloaded the repository, installed driver, binded matlab (for SDR blade), check the estructure of the main folder

```text
ECHO/
├── benchmarks/
│   ├── ECHO_samples.xlsx
│   ├── evaluate_ablation_echo_progress.mat
│   ├── m1_evaluate_ablation_ECHO.m
│   ├── m2_ablation_metrics_ECHO.m
│   ├── results_ablation_ECHO.xlsx
│   └── ECHO_ablation_detailed_captures.xlsx
├── data/
│   └── Here you have to put mat files.
├── src/
│   ├── figures/
│   │     ├── figures/
│   │     │       └── Here you find .fig, .pdf and .png of every figure
│   │     ├── plot_diagnostico_radar.m
│   │     ├── plot_figure2_frontend.m
│   │     ├── plot_figure3_iq_correction.m
│   │     ├── plot_figure4_vital_signs.m
│   │     ├── plot_figure5_validation.m
│   │     └── plot_figure6.m
│   ├── cw.m
│   ├── echo_gui
│   ├── frontend_dsp.m
│   ├── main.m
│   ├── processing_vital_signs.m
│   ├── processing_vital_sign_ablation.m
│   └── replotear.m
├── tests/
│   └── bootstrap_comparison.m
│   |── compare_traditional.m
│   |── comparation_ECHO_vs_basic.xlsx
│   |── comparation_ECHO_vs_basic.mat
│   └── search_rejected_capture.m
├── setupProject.m
└── README.md
```

## What does it does?

### ECHO_samples.xlsx

Here you can register the real values of your recordings. Place at the sheet "Samples" your measurements. You will find something like this table

| ID | REAL RR | REAL HR |
|----|---------|---------|
| 1_1 | 16 | 65 |
| 1_2 | 14 | 61 |

ID numbes is according your number subject and subject's measurement. For example: Subject number 1 and it is first samples, its ID is ID1_1, subject number 4 and it is its fourth samples, its ID is 4_4.

### m1_evaluate_ablation_ECHO.m

Run this script for evaluate ablation. This compares ECHO traditional and ECHO stage-per-stage. This script needs ECHO_samples.xlsx, processing_vital_sign_ablation.m and processing_vital_sign.m. The output are results_ablation_ECHO.xlsx and evaluate_ablation_echo_progress.mat

### m2_ablation_metrics_ECHO.m

This required ECHO_samples.xlsx and results_ablation_ECHO.xlsx. This calculated metrics per stage (orignal pipeline, without carrier correction, correction circle kaasa and no cubic detrend). It generates ECHO_ablation_detailed_captures.xlsx

### data (folder)

Here you need to put .mat files. For testing, you will find (on OSF repository) 70 .mat files and 3 extra .mat from measure without subject.

### cw.m

You need to configure blade serial (if you are using blade nuand x4A).

```matlab
cfg.serial = 'YOUR_BLADERF_SERIAL'; % Replace with the serial number of your SDR.
```

cw configures a bladeRF SDR and performs continuous complex I/Q data acquisition for the ECHO platform. It generates a low-IF transmit tone, verifies receiver gain, measures baseline signal levels, optionally calibrates the transmit amplitude, and records a continuous block of received samples with integrity diagnostics.

#### Outputs

- `rx_continuous`: acquired complex I/Q samples.
- `cfg`: structure with SDR configuration, acquisition settings, and quality diagnostics.

#### What It Does

- Opens and configures the bladeRF SDR.
- Sets carrier frequency, sampling rate, bandwidth, gains, and streaming buffers.
- Measures a zero-input baseline.
- Waits for TX settling and checks the received signal level.
- Optionally performs TX amplitude autocalibration.
- Captures continuous I/Q data.
- Reports overruns, incomplete blocks, saturation, and other acquisition diagnostics.

#### Requirements

- MATLAB
- bladeRF MATLAB interface
- bladeRF 2.0 micro xA4 SDR

#### Example

```matlab
[rx_continuous, cfg] = cw();
```

This is a function used by main.m

### frontend_dsp

Converts the received Low-IF I/Q signal to complex
baseband and performs multi-stage decimation. This is a function used by main.m

### frontend_dsp.m

frontend_dsp converts a received Low-IF complex I/Q signal to complex baseband and applies a three-stage FIR decimation chain. It also estimates the actual received tone frequency, reports spectral contrast, and returns front-end diagnostics in front_info.

#### Inputs

- `iq_in`: complex Low-IF I/Q samples.
- `cfg`: configuration structure with at least:
  - `cfg.fs` — input sampling rate in Hz
  - `cfg.tx_tone_hz` — nominal Low-IF tone frequency in Hz
  - `cfg.debug_plots` — optional logical flag for diagnostic plots

#### Outputs

- `iq_out`: decimated complex baseband I/Q samples.
- `Fs`: output sampling rate in Hz.
- `front_info`: structure with front-end diagnostics:
  - `nominal_hz`
  - `measured_hz`
  - `offset_hz`
  - `contrast_db`
  - `exceeded_2khz`
  - `mix_frequency_hz`

#### What It Does

- Validates the input signal and configuration.
- Removes the complex DC component.
- Estimates the received Low-IF tone frequency.
- Mixes the signal down to baseband using the measured tone.
- Applies three FIR decimation stages.
- Returns the decimated signal and diagnostic information.

#### Example

```matlab
cfg = struct();
cfg.fs = 1e6;
cfg.tx_tone_hz = 100e3;
cfg.debug_plots = false;
[iq_out, Fs, front_info] = frontend_dsp(iq_in, cfg);
```

### processing_vital_signs.m

processing_vital_signs estimates respiratory rate (rpm_est) and heart rate (bpm_est) from a complex baseband I/Q signal. It applies residual carrier-offset compensation, dynamic I/Q centering, phase extraction, cubic detrending, filtering, spectral peak selection, and confidence-based rejection. It also returns an info structure with intermediate signals, quality metrics, and diagnostic data.

#### Inputs

- `buffer_IQ`: complex baseband I/Q samples.
- `Fs`: sampling frequency in Hz.
- `dHP`: high-pass filter applied to the phase signal.
- `dLP_rr`: low-pass filter used to extract the respiratory signal.

#### Outputs

- `rpm_est`: estimated respiratory rate in breaths per minute.
- `bpm_est`: estimated heart rate in beats per minute.
- `info`: structure with diagnostics, intermediate signals, and confidence metrics.

#### What It Does

- Validates the input signal and filter sampling rate.
- Compensates residual Tx-Rx carrier-frequency offset.
- Estimates and tracks the I/Q circle center.
- Extracts phase and removes cubic trend.
- Filters the signal for respiration and heart-rate analysis.
- Estimates RR using robust spectral peak selection and window consistency.
- Estimates HR using spectral analysis, autocorrelation, and harmonic-aware fusion.
- Rejects estimates when confidence criteria are not met.

#### Example

```matlab
[rpm_est, bpm_est, info] = processing_vital_signs(buffer_IQ, Fs, dHP, dLP_rr);
```

This is a function used by main.m

### main.m

Executes the main ECHO processing pipeline, from raw I/Q data acquisition to physiological parameter estimation and visualization.

### processing_vital_signs_ablation

Estimates respiratory rate (rpm_est) and heart rate (bpm_est) from a complex I/Q signal. It applies residual carrier-offset correction, dynamic I/Q centering, phase extraction, detrending, filtering, and robust spectral selection. It also returns an info structure with internal diagnostics, confidence metrics, and intermediate signals.

#### Inputs

- `buffer_IQ`: complex baseband I/Q signal.
- `Fs`: sampling frequency in Hz.
- `dHP`: high-pass filter for the phase signal.
- `dLP_rr`: low-pass filter for the respiratory signal.
- `opts` (optional): structure with logical ablation flags.
  - `opts.use_carrier_correction`
  - `opts.use_dynamic_center`
  - `opts.use_cubic_detrend`

If opts is omitted, all three options are enabled by default.

#### Outputs

- `rpm_est`: estimated respiratory rate in breaths per minute.
- `bpm_est`: estimated heart rate in beats per minute.
- `info`: structure with diagnostics, confidence indicators, and intermediate signals.

#### Example

```matlab
Fs = 20;  % Example sampling rate
dHP = designfilt('highpassiir', ...
    'FilterOrder', 4, ...
    'HalfPowerFrequency', 0.04, ...
    'SampleRate', Fs);
dLP_rr = designfilt('lowpassiir', ...
    'FilterOrder', 4, ...
    'HalfPowerFrequency', 0.8, ...
    'SampleRate', Fs);
opts = struct();
opts.use_carrier_correction = true;
opts.use_dynamic_center = true;
opts.use_cubic_detrend = true;
[rpm_est, bpm_est, info] = processing_vital_signs_ablation( ...
    buffer_IQ, Fs, dHP, dLP_rr, opts);
```

### replotear.m

replotear reloads a .mat recording and reprocesses it with the current ECHO pipeline. It converts the raw low-IF signal to baseband, designs the physiological filters, runs vital-sign estimation, and optionally displays the diagnostic figure or generates paper-ready figures.

#### Inputs

- `archivo`: recording file name or full path to a .mat file.
- `mostrar_figura` (optional): logical flag to show the diagnostic plot. Default: true.
- `generar_figuras_paper` (optional): logical flag to generate paper figures. Default: false.
- `directorio_figuras` (optional): output folder for paper figures. Default: `fullfile(pwd,'tests','paper_figures')`.

#### Outputs

- `rpm`: estimated respiratory rate in breaths per minute.
- `bpm`: estimated heart rate in beats per minute.
- `info`: diagnostics from the vital-sign pipeline.
- `front_info`: diagnostics from the front-end DSP stage.

#### What it does

- Loads the .mat file.
- Extracts rx_continuous or rx, plus cfg.
- Runs frontend_dsp to obtain baseband I/Q data.
- Designs the physiological filters.
- Calls processing_vital_signs.
- Prints the final estimates.
- Optionally shows the diagnostic figure and/or saves paper figures.

#### Example

```matlab
[rpm, bpm, info, front_info] = replotear('S1_1.mat');
[rpm, bpm, info, front_info] = replotear( ...
    'S1_1.mat', true, true, 'C:\Users\Nitro5\MATLAB Drive\ECHO\figures');
```

### compare_traditional.m

compare_traditional compares a conventional phase-demodulation baseline against the full ECHO pipeline over all valid .mat recordings it finds. It loads the ground-truth RR/HR values from an Excel reference file, processes each capture with the shared front-end, estimates respiratory and heart rates with both methods, and computes coverage, MAE, and RMSE.

#### What It Does

- Finds all valid S*.mat recordings in the data folder.
- Loads RR/HR references from the Samples sheet of ECHO_samples.xlsx.
- Runs the common digital front-end on each recording.
- Estimates RR/HR with:
  - `processing_vital_signs` for the full ECHO pipeline
  - `estimar_baseline` for the conventional method
- Builds detailed tables and summary metrics.
- Saves the results to Excel and MAT files.

#### Required Files

- data/ folder with the .mat recordings
- benchmarks/ECHO_samples.xlsx
- Sheet name: Samples

#### Outputs

- comparation_ECHO_vs_basic.xlsx
- comparation_ECHO_vs_basic.mat

#### Example

Run it from MATLAB by opening the project and executing:

```matlab
compare_traditional
```

### search_rejected_capture.m

search_rejected_capture scans the available .mat recordings and looks for one where respiratory rate is accepted but heart rate is rejected by the current pipeline. It calls replotear on each recording until it finds a capture with finite RR, NaN HR, and a low-confidence HR flag.

#### What It Does

- Searches for files named S*.mat under the data folder.
- Skips files that do not match the expected naming pattern.
- Reprocesses each recording with replotear.
- Selects the first recording that satisfies:
  - RR is finite
  - HR is NaN
  - `info_test.hr_low_confidence` is true
  - `info_test.hr_candidate_bpm` is finite
- Prints the selected recording in the console.

#### Output

- No function output arguments.
- Prints the selected file path and the associated RR/HR diagnostics.
- Issues a warning if no recording matches the criteria.

#### Example

```matlab
run('tests/search_rejected_capture.m')
```

### bootstrap_comparison.m

bootstrap_comparison estimates the difference in mean absolute error (MAE) between the ECHO pipeline and the conventional baseline using a cluster bootstrap over participants. It loads the detailed comparison table, resamples participants with replacement, and computes a 95% confidence interval for the MAE difference for both respiratory rate (RR) and heart rate (HR).

#### What It Does

- Loads the comparison results from comparacion_ECHO_vs_basico.xlsx.
- Uses the Detalle sheet as input.
- Performs cluster bootstrap resampling at the participant level.
- Computes the MAE difference:
  - ECHO MAE minus baseline MAE
- Repeats the process for:
  - RR
  - HR
- Prints the estimated difference and 95% confidence interval.

#### Required Data

The input table must contain these columns:

- Participante
- RR_referencia
- RR_basico
- RR_ECHO
- HR_referencia
- HR_basico
- HR_ECHO

#### Example

Run the script directly from MATLAB:

```matlab
run('tests/bootstrap_comparison.m')
```

### setupProject.m

setupProject configures the MATLAB path for the project by adding the src folder and all of its subfolders. It returns the project root directory and prints a confirmation message when the setup is complete.

#### Output

- `projectDir`: full path to the project root folder.

#### What It Does

- Detects the folder where setupProject.m is located.
- Adds src and all subfolders to the MATLAB path.
- Prints a message confirming the project paths were configured.

#### Example

```matlab
projectDir = setupProject();
```

## License
