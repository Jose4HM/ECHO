# ECHO — Modular MATLAB software for contactless respiratory and heart rate estimation

ECHO (Experimental Continuous-Wave Human Observation) is a modular MATLAB package for estimating respiratory rate (RR) and heart rate (HR) from complex I/Q recordings acquired with a software-defined continuous-wave radar. It combines low-intermediate-frequency (low-IF) downconversion, residual carrier-offset compensation, dynamic I/Q centering, phase processing, and confidence-based estimation.

In an evaluation of 70 recordings from eight resting participants, ECHO returned RR estimates for 60 recordings (85.7%) and HR estimates for 63 (90.0%). On the common valid subsets, ECHO reduced RR mean absolute error (MAE) by 44.9% and root mean square error (RMSE) by 68.7% compared with conventional arctangent demodulation. For HR, ECHO yielded a smaller reduction in MAE and an increase in RMSE. The recordings and intermediate outputs support offline reproduction of the study.

## Requirements

- MATLAB R2026a and Signal Processing Toolbox.
- For live acquisition, a Nuand bladeRF 2.0 micro xA4 with the bladeRF MATLAB bindings and drivers. The documented hardware configuration uses firmware `2.6.0-git-09c82087`, FPGA image `0.16.0` or later, and `libbladeRF` `2.6.0` or later.

## Quick start

Clone [the ECHO repository](https://github.com/Jose4HM/ECHO) or download it as a ZIP archive.

```bash
git clone https://github.com/Jose4HM/ECHO.git
```

Open the repository root as the current folder in MATLAB and add the source files to the search path.

```matlab
setupProject();
```

### Reprocess an existing recording

Download the MAT files from the [ECHO dataset on OSF](https://osf.io/sdm5b/files/osfstorage) and place them directly in `data/`. The dataset comprises 70 participant recordings and three empty-scene recordings, approximately 16.4 GB in total. Keep the original filenames so the analysis can match recordings to reference measurements.

```matlab
[rr, hr, info, front_info] = replotear(fullfile('data', 'S1_1.mat'), false);
```

The recording must contain complex I/Q samples in `rx_continuous` or `rx` and the acquisition settings in `cfg`. The function returns RR in breaths/min, HR in beats/min, and diagnostic structures from both processing stages. A rejected estimate is represented by `NaN`.

### Launch the GUI or acquire new data

Run `echo_gui` to open the MATLAB interface.

For live acquisition on Windows, install the drivers and MATLAB bindings using Nuand's [bladeRF installer](https://www.nuand.com/win_installers/) and [Windows installation guide](https://www.nuand.com/bladeRF-doc/guides/bladeRF_windows_installer.pdf). Device configuration is covered in the [bladeRF wiki](https://github.com/Nuand/bladeRF/wiki).

Set `cfg.serial` in [cw.m](src/cw.m) to your device's serial number. In MATLAB, verify that `which bladeRF` returns the path to the binding, then run `main` to acquire data, estimate RR and HR, and display the diagnostic figure.

## Repository layout

| Path | Contents |
| --- | --- |
| [setupProject.m](setupProject.m) | Registers the source and figure scripts on the MATLAB path. |
| [src/](src/) | Acquisition, signal processing, offline replay, and GUI. |
| [src/figures/](src/figures/) | Radar diagnostic and publication figure scripts. |
| [src/figures/paper_figures/](src/figures/paper_figures/) | Figure exports in FIG, PDF, and PNG formats. |
| `data/` | Local folder for the MAT recordings downloaded from OSF. |
| [benchmarks/](benchmarks/) | Reference measurements, ablation scripts, and result workbooks. |
| [tests/](tests/) | Conventional-baseline comparison, participant-level bootstrap, and rejected-capture search. |

## Processing modules

| Module | Role |
| --- | --- |
| [cw.m](src/cw.m) | Configures the SDR, transmits a low-IF tone, and returns complex I/Q samples and acquisition diagnostics, including overruns, incomplete blocks, and saturation. |
| [frontend_dsp.m](src/frontend_dsp.m) | Estimates the received low-IF tone, mixes to complex baseband, and decimates through three FIR stages. Returns the baseband samples, output sampling rate, and low-IF diagnostics. |
| [processing_vital_signs.m](src/processing_vital_signs.m) | Compensates residual offset, tracks the I/Q circle center, extracts and detrends phase, and estimates RR and HR with confidence checks. Takes baseband I/Q, its sampling rate, and two filters designed at that rate. |
| [processing_vital_signs_ablation.m](src/processing_vital_signs_ablation.m) | Evaluates individual processing stages through `use_carrier_correction`, `use_dynamic_center`, and `use_cubic_detrend`. All three are enabled by default. Disabling dynamic centering uses a single global Kasa circle fit. |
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

Use one reference row per recording. The metrics script matches IDs across workbooks and checks that each variant has the same set of recordings.

### Ablation study

After running `setupProject()` from the repository root, run the evaluator followed by the metrics script.

```matlab
run(fullfile('benchmarks', 'm1_evaluate_ablation_ECHO.m'));
run(fullfile('benchmarks', 'm2_ablation_metrics_ECHO.m'));
```

1. **Evaluation.** The first script selects study recordings for participants 1–8 and sample indices 1–10. It generates `benchmarks/results_ablation_ECHO.xlsx` (sheets `Resultados` and `Resumen`) and the checkpoint `evaluate_ablation_echo_progress.mat`.
2. **Metrics.** The second script matches estimates to reference measurements by recording ID. It reports coverage, MAE, and RMSE per variant and also compares variants over the common valid subsets, separately for RR and HR. It exports the per-capture results to `benchmarks/ECHO_ablation_detailed_captures.xlsx` (sheet `Detalle`).

| Variant in `Resultados` | Pipeline configuration |
| --- | --- |
| `Original_control` | Original ECHO processing function. |
| `Base_ablacion` | Ablation function with all three stages enabled. |
| `Sin_correccion_portadora` | Residual carrier-offset correction disabled. |
| `Centro_IQ_estatico_Kasa` | Dynamic I/Q centering replaced by a single global Kasa circle fit. |
| `Sin_detrend_cubico` | Cubic detrending disabled. |

### Conventional comparison and bootstrap

```matlab
run(fullfile('tests', 'compare_traditional.m'));
```

This compares ECHO with conventional arctangent demodulation using the same recordings and front end. It writes `tests/comparation_ECHO_vs_basic.xlsx` and `tests/comparation_ECHO_vs_basic.mat`. The bootstrap script uses the `Detalle` sheet to calculate participant-clustered 95% confidence intervals for the difference in MAE (ECHO minus baseline).

To find an example of a rejected heart-rate estimate, run `run(fullfile('tests', 'search_rejected_capture.m'))` from the repository root after setup. It reports the first capture with a valid RR and a finite HR candidate that the pipeline rejects for low confidence.

### Filename checks before reproducing the figures and bootstrap

Some scripts still use earlier names. Align these references with the current filenames before running the affected workflow.

| Script | Reference to align |
| --- | --- |
| [plot_figura6.m](src/figures/plot_figura6.m) | Change the workbook pattern from `resultados_ablacion_ECHO*.xlsx` to `results_ablation_ECHO.xlsx`. The script reads `Resultados` and `Resumen`. |
| [bootstrap_comparison.m](tests/bootstrap_comparison.m) | Set the input workbook to `comparation_ECHO_vs_basic.xlsx`. |
| [replotear.m](src/replotear.m) | For optional plotting, align the calls to `plot_diagnostic_radar` and `plot_figure2_frontend` and check that the function declarations match their filenames. The offline example above runs with plotting disabled. |

## License
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

ECHO is free software released under the [GNU General Public License v3.0](LICENSE). You can redistribute it and modify it under the terms of that license; any distributed derivative work must also be released under GPL v3 with its source code.

## How to cite

If you use ECHO, please cite:

> Hancco Mamani, J. A., and Hilario Tacuri, A. ECHO: MATLAB software for contactless respiratory-rate and heart-rate estimation using SDR-based continuous-wave radar. *SoftwareX*, 202X.