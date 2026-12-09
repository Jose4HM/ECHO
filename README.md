# ECHO — Modular MATLAB software for contactless respiratory and heart rate estimation
[![DOI](https://zenodo.org/badge/github/1413847403.svg)](https://doi.org/10.5281/zenodo.24898985)

ECHO (Experimental Continuous-Wave Human Observation) is a modular MATLAB package for estimating respiratory rate (RR) and heart rate (HR) from complex I/Q recordings acquired with a software-defined continuous-wave radar. It combines low-intermediate-frequency (low-IF) downconversion, residual carrier-offset compensation, dynamic I/Q centering, phase processing, and confidence-based estimation.

On 70 development recordings from eight resting participants, ECHO accepted RR in 61 recordings (87.1%) and HR in 63 (90.0%). Batch tools report the errors with and without rejection, compare ablation variants on common recordings, and compare ECHO with conventional arctangent demodulation (AD) on paired recordings.

## Requirements

- MATLAB R2026a and Signal Processing Toolbox.
- For live acquisition, a Nuand bladeRF 2.0 micro xA4 with the bladeRF MATLAB bindings and drivers. The documented hardware configuration uses firmware `2.6.0-git-09c82087`, FPGA image `0.16.0` or later, and `libbladeRF` `2.6.0` or later.

## Quick start

To reproduce the paper, clone the `v9.5` release or download its ZIP archive from the [GitHub releases page](https://github.com/Jose4HM/ECHO/releases).

```bash
git clone --branch v9.5 https://github.com/Jose4HM/ECHO.git
```

Open the repository root as the current folder in MATLAB and add the source files to the search path.

```matlab
setupProject();
```

### Reprocess an existing recording

For a quick offline test, download just [S1_1.mat](https://osf.io/download/6afcfe8718d89d01a041da6a/) (about 239 MB) and place it in `data/`. For the full study, download the participant recordings from the [OSF deposit](https://osf.io/sdm5b/files/osfstorage), DOI [10.17605/OSF.IO/SDM5B](https://doi.org/10.17605/OSF.IO/SDM5B). Keep the original filenames so the analysis can match recordings to references. The three empty-scene files are separate from the 70 participant recordings.

```matlab
[rr, hr, info, front_info] = replotear('S1_1.mat', false);
```

The recording must contain complex I/Q samples in `rx_continuous` or `rx` and the acquisition settings in `cfg`. The function returns RR in breaths/min, HR in beats/min, and diagnostic structures from both processing stages. A rejected estimate is represented by `NaN`.

With the default settings, the example gives approximately 16.57 breaths/min and 69.95 bpm. Its reference values are 16 breaths/min and 65 bpm.

### Check the software with synthetic data

```matlab
[iq, cfg, truth] = generate_synthetic_iq('RR', 16, 'HR', 72, ...
    'SNR_dB', 20, 'FreqOffset', 0.05, 'CenterDrift', 0.3-0.1i, 'Seed', 7);
rng(1);
results = validate_with_synthetic(2);
```

The validator generates its own signals, uses the same rate pairs for all seven conditions and reports coverage and MAE for accepted estimates. Its default is 20 captures per condition. The test enters the estimator at baseband. To test acquisition-format input and the frontend, generate a low-IF MAT file and replay it:

```matlab
file = fullfile(tempdir, 'echo_synthetic_lowif.mat');
generate_synthetic_iq('Mode', 'lowif', 'Duration', 45, ...
    'RR', 16, 'HR', 72, 'Seed', 7, 'OutFile', file);
[rr, hr, info, front_info] = replotear(file, false);
```

Use the same file and default filter settings in `echo_gui` to check the GUI's replay path against the command-line outputs. The GUI also exposes **Synthetic signals** for generation and validation and **Ablation** for the batch workflow.

### Launch the GUI or acquire new data

Run `echo_gui` to open the MATLAB interface.

For live acquisition on Windows, install the drivers and MATLAB bindings using Nuand's [bladeRF installer](https://www.nuand.com/win_installers/) and [Windows installation guide](https://www.nuand.com/bladeRF-doc/guides/bladeRF_windows_installer.pdf). Device configuration is covered in the [bladeRF wiki](https://github.com/Nuand/bladeRF/wiki).

Verify that `which bladeRF` locates the MATLAB binding, then run `main` or use **Acquisition** in `echo_gui`. ECHO automatically selects the device when one bladeRF is connected. To select among multiple devices, set the serial number in the MATLAB session before starting acquisition:

```matlab
setenv('ECHO_BLADERF_SERIAL', 'YOUR_DEVICE_SERIAL');
```

To clear the selection, call `setenv('ECHO_BLADERF_SERIAL', '')`.

## Repository layout

| Path | Contents |
| --- | --- |
| [setupProject.m](setupProject.m) | Registers the source and figure scripts on the MATLAB path. |
| [src/](src/) | Acquisition, signal processing, offline replay, and GUI. |
| [src/figures/](src/figures/) | Radar diagnostic and publication figure scripts. |
| [src/figures/paper_figures/](src/figures/paper_figures/) | Figure exports in FIG, PDF, and PNG formats. |
| [data/](data/) | Local folder for the MAT recordings downloaded from OSF. |
| [benchmarks/](benchmarks/) | Reference measurements, evaluation scripts M1–M4, and study results. |
| [tests/](tests/) | Conventional-baseline comparison, participant-level bootstrap, and rejected-capture search. |

## Processing modules

| Module | Role |
| --- | --- |
| [cw.m](src/cw.m) | Configures the SDR, transmits a low-IF tone, and returns complex I/Q samples and acquisition diagnostics, including overruns, incomplete blocks, and saturation. |
| [frontend_dsp.m](src/frontend_dsp.m) | Estimates the received low-IF tone, mixes to complex baseband, and decimates through three FIR stages. Returns the baseband samples, output sampling rate, and low-IF diagnostics. |
| [processing_vital_signs.m](src/processing_vital_signs.m) | Compensates residual offset, centers I/Q, extracts and filters phase, and estimates RR and HR with confidence checks. The optional flags `use_carrier_correction` and `use_dynamic_center` are enabled by default. Disabling dynamic centering uses a single global Kasa circle fit. |
| [main.m](src/main.m) | Runs live acquisition and the full pipeline, then opens a diagnostic figure. |
| [echo_gui.m](src/echo_gui.m) | Opens the graphical interface for working with captures, estimates, and diagnostics. |
| [replotear.m](src/replotear.m) | Reprocesses a saved MAT recording with the current pipeline. |

### Use the processing functions directly

With a raw low-IF vector `rx` and its capture configuration `cfg` (including `cfg.fs` and `cfg.tx_tone_hz`), run the front end and design the filters at the returned baseband sampling rate.

```matlab
[iq, Fs, front_info] = frontend_dsp(rx, cfg);
dHP = designfilt('highpassiir', 'FilterOrder', 4, ...
    'HalfPowerFrequency', 0.04, 'SampleRate', Fs);
dLP_rr = designfilt('lowpassiir', 'FilterOrder', 4, ...
    'HalfPowerFrequency', 0.8, 'SampleRate', Fs);
[rr, hr, info] = processing_vital_signs(iq, Fs, dHP, dLP_rr);
```

## Reproduce the benchmarks

The `Samples` sheet in [ECHO_samples.xlsx](benchmarks/ECHO_samples.xlsx) uses its first three columns for the sample ID, reference RR, and reference HR, in that order. Enter the ID as text in `participant_sample` format. For example, participant 1's second recording, `S1_2.mat`, uses the ID `1_2`.

| Column | Value |
| --- | --- |
| A | Sample ID, e.g. `1_2` |
| B | Reference RR in breaths/min |
| C | Reference HR in beats/min |

Use one reference row per recording. The metrics function matches IDs across workbooks and identifies the recordings accepted by the configurations being compared.

### Ablation study

Run the complete study from the repository root:

```matlab
setupProject();
outputs = reproduce_ablation_ECHO();
```

Use `reproduce_ablation_ECHO(false)` to generate the three workbooks without plotting. The workflow checks the IDs in `data/S<participant>_<sample>.mat` against the `Samples` sheet before processing. It reports duplicate IDs, recordings missing a reference, and references missing a recording. The number of matched recordings determines the expected output sizes.

To run the modules separately, use:

```matlab
run(fullfile('benchmarks', 'm1_evaluate_ablation_ECHO.m'));
m2_ablation_metrics_ECHO();
m3_rejection_analysis_ECHO();
```

1. **Evaluation.** M1 processes the recordings in `data` and writes `benchmarks/M1_results_ablation_ECHO.xlsx` with the `Resultados` and `Resumen` sheets.
2. **Metrics.** M2 matches estimates to reference measurements by recording ID. It reports per-variant and common-subset errors for RR and HR in `benchmarks/M2_ECHO_ablation_detailed_captures.xlsx`.
3. **Rejection.** M3 reads the same M1 workbook and generates `benchmarks/M3_rejection_analysis_ECHO.xlsx` and figures.

| Variant in `Resultados` | Pipeline configuration |
| --- | --- |
| `Base_ECHO` | Full ECHO configuration with both options enabled. |
| `Sin_correccion_portadora` | Residual carrier-offset correction disabled. |
| `Centro_IQ_estatico_Kasa` | Dynamic I/Q centering replaced by a single global Kasa circle fit. |

### Conventional comparison and bootstrap

```matlab
run(fullfile('tests', 'compare_traditional.m'));
run(fullfile('tests', 'bootstrap_comparison.m'));
```

This compares ECHO with conventional arctangent demodulation using the same recordings and front end. It writes `tests/comparation_ECHO_vs_basic.xlsx` and `tests/comparation_ECHO_vs_basic.mat`. The bootstrap script uses the `Detalle` sheet to calculate participant-clustered 95% confidence intervals for the difference in MAE (ECHO minus baseline).

To find an example of a rejected heart-rate estimate, run `run(fullfile('tests', 'search_rejected_capture.m'))` from the repository root after setup. It reports the first capture with a valid RR and a finite HR candidate that the pipeline rejects for low confidence.

### Regenerating figures

The paper figure numbers are separate from the identifiers in the GUI. Use the dashboard screenshot for the interface and reprocess `S8_6.mat` to export the I/Q correction and vital-sign diagnostics:

```matlab
[rr, hr, info] = replotear('S8_6.mat', false);
figureFolder = fullfile(tempdir, 'echo_paper_figures');
plot_figure3_iq_correction(info, figureFolder);
plot_figure4_vital_signs(rr, hr, info, figureFolder);
```

The GUI can also export the frontend, an accepted-versus-rejected case, and the three-configuration benchmark as supporting material.

| Paper result | Source |
| --- | --- |
| ECHO–AD comparison | `Resumen_total` and `Subconjunto_comun` in `tests/comparation_ECHO_vs_basic.xlsx` |
| Rejection table and MAE–coverage curves | `Metricas`, `Candidatos_rechazados` and `MAE_cobertura` in the M3 workbook; M3 also exports the ready-to-review plots to `benchmarks/figures/` |
| Common-subset ablation table | `Comparacion_comun` in the M2 workbook, filtered to `Todas_las_variantes` |

For the M3 curves, rank by one indicator at a time, with coverage computed relative to all recordings with a reference for that rate. The full-pipeline acceptance point is available in `Metricas`. The workflow keeps finite rejected candidates in the rejection workbook; a missing candidate is a separate outcome.

### Computational cost

Run M4 in a fresh MATLAB process, with the participant recordings in `data/`:

```matlab
setupProject();
report = m4_benchmark_performance_ECHO();
```

M4 locates the project from the script and saves the report in `benchmarks/M4_performance_ECHO.json`. The report includes loading, frontend, filter design, estimation, full processing time, peak resident memory on Windows, and I/Q array sizes. For a short run, use `m4_benchmark_performance_ECHO([], [tempname '.json'], 2)`.

The [archived M4 report for the paper](benchmarks/M4_paper_performance_ECHO.json) contains the measured run over 70 captures. The script [`benchmark_echo`](benchmarks/benchmark_echo.m) is available for repeated timing of selected captures.

## License
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

ECHO is free software released under the [GNU General Public License v3.0](LICENSE). You can redistribute it and modify it under the terms of that license; any distributed derivative work must also be released under GPL v3 with its source code.

The recordings are distributed separately under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), as stated in the [dataset README](https://osf.io/sdm5b/files/osfstorage/6afd278b1216e087147e8c9d).

## How to cite

For the software, use the version-specific citation in [CITATION.cff](CITATION.cff) or the identifier linked from the [v9.5 release](https://github.com/Jose4HM/ECHO/releases/tag/v9.5). Cite the recordings separately using the OSF dataset DOI [10.17605/OSF.IO/SDM5B](https://doi.org/10.17605/OSF.IO/SDM5B).
