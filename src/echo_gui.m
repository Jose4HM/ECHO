function varargout = echo_gui()
% =========================================================================
% ECHO_GUI - Graphical interface for the ECHO platform
%
% Usage:
%   echo_gui - just run it :)
% This script must be at src with the rest of the scripts
%
% The GUI was designed to NOT modify any of these files; it only calls them:
%   - "New Acquisition": reproduces the flow of main.m
%         cw()  ->  frontend_dsp()  ->  processing_vital_signs()
%   - "reanalizar .mat": calls replotear(file, false, ...).
%   - "Synthetic signals": calls generate_synthetic_iq and validate_with_synthetic.
%   - "Ablation": calls reproduce_ablation_ECHO (M1, M2 and M3).
%   - "Analysis Figures" tab: calls the functions in src/figures
%     (plot_diagnostic_radar, plot_figura2..6) using the loaded analysis. 
%     Before run FIgure 5, you must run ablation study
%     If custom filters are enabled, instead of replotting, it uses
%     frontend_dsp + processing_vital_signs with the specified filters.
%
% Requirements: MATLAB R2020b (acording dependencies, tested and wrote in R2026a) 
% or later, Signal Processing Toolbox.
% =========================================================================

scriptDir = fileparts(mfilename('fullpath'));
projectDir = fileparts(scriptDir);
addpath(scriptDir);
figDir = fullfile(scriptDir, 'figures');
if isfolder(figDir), addpath(figDir); end
syntheticDir = fullfile(scriptDir, 'synthetic_signal');
if isfolder(syntheticDir), addpath(syntheticDir); end

% Default values (the same ones used by main.m and replotear.m)
DEF.fc_hp  = 0.04;
DEF.lp_rr  = 0.80;
DEF.order  = 4;

S = struct('rx', [], 'cfg', [], 'iq', [], 'Fs', NaN, ...
    'rpm', NaN, 'bpm', NaN, 'info', [], 'front_info', [], ...
    'source', '', 'file', '');
curDlg = [];

fig = uifigure('Name', 'ECHO - CW Vital Signs Radar', ...
    'Position', [60 60 1440 860]);

SIDE_W = 340;
gMain = uigridlayout(fig, [2 3]);
gMain.ColumnWidth = {48, SIDE_W, '1x'};
gMain.RowHeight   = {'1x', 22};
gMain.Padding = [0 0 8 4];
gMain.ColumnSpacing = 6;

% ---------------- Icons for lateral panel: makes easier identify them-------------------------
secIcons  = {'⏺', '📂', '⚙', '📋', '∿', '▥'};
secTitles = {'Acquisition', 'Reanalysis', 'Physiological Filters', 'Diagnosis', ...
    'Synthetic signals', 'Ablation'};
secTips   = {'Acquisition (main.m workflow)', 'Reanalysis of a .mat file (replotear.m)', ...
    'Physiological Filters', 'Diagnostic Table', 'Generate and validate synthetic I/Q', ...
    'Run the M1, M2 and M3 benchmarks'};
nSec = numel(secTitles);
COL_BAR = [0.92 0.92 0.92];
COL_ACT = [0.78 0.87 1.00];

gBar = uigridlayout(gMain, [nSec+1 1]);
gBar.Layout.Row = [1 2]; gBar.Layout.Column = 1;
gBar.RowHeight = [repmat({42}, 1, nSec), {'1x'}];
gBar.Padding = [4 8 4 8];
gBar.RowSpacing = 6;
gBar.BackgroundColor = COL_BAR;
barBtns = gobjects(1, nSec);
for k = 1:nSec
    barBtns(k) = uibutton(gBar, 'Text', secIcons{k}, 'FontSize', 18, ...
        'Tooltip', secTips{k}, 'BackgroundColor', COL_BAR, ...
        'ButtonPushedFcn', @(src,~) toggleSection(src.UserData));
    barBtns(k).UserData = k;
end

pSide = uipanel(gMain, 'BorderType', 'line');
pSide.Layout.Row = 1; pSide.Layout.Column = 2;
gSide = uigridlayout(pSide, [2 2]);
gSide.RowHeight = {28, '1x'};
gSide.ColumnWidth = {'1x', 30};
gSide.Padding = [8 6 6 6];
lblSideTitle = uilabel(gSide, 'Text', '', 'FontWeight', 'bold', 'FontSize', 14);
uibutton(gSide, 'Text', '«', 'Tooltip', 'Hide panel', ...
    'ButtonPushedFcn', @(~,~) collapseSide());
secPanels = gobjects(1, nSec);
for k = 1:nSec
    secPanels(k) = uipanel(gSide, 'BorderType', 'none', 'Visible', 'off');
    secPanels(k).Layout.Row = 2; secPanels(k).Layout.Column = [1 2];
end
activeSec = 0;
sideOpen = false;
NOTE = {'FontAngle', 'italic', 'FontColor', [0.4 0.4 0.4], 'WordWrap', 'on'};

% --- Section 1: Procurement ---
gAcq = uigridlayout(secPanels(1), [7 1]);
gAcq.RowHeight = {38, 24, 36, 12, 36, 36, '1x'};
gAcq.Padding = [0 4 0 0];
btnCapture = uibutton(gAcq, 'Text', '▶  New capture (cw.m)', ...
    'FontWeight', 'bold', 'BackgroundColor', [0.85 0.93 1.0], ...
    'ButtonPushedFcn', @(~,~) onCapture());
chkAutoSave = uicheckbox(gAcq, 'Text', 'Automatically save .mat capture', 'Value', true);
uilabel(gAcq, 'Text', 'Hardware (serial, gain, duration): edit in cw.m', NOTE{:});
uilabel(gAcq, 'Text', '');
btnSaveCap = uibutton(gAcq, 'Text', '💾  Save capture...', ...
    'ButtonPushedFcn', @(~,~) onSaveCapture());
uilabel(gAcq, 'Text', 'It is saved as rx_continuous + cfg (-v7.3), compatible with replotear.m.', NOTE{:});

% --- Section 2: Reanalysis ---
gRe = uigridlayout(secPanels(2), [6 2]);
gRe.RowHeight = {20, 26, 38, 24, 36, '1x'};
gRe.ColumnWidth = {'1x', 34};
gRe.Padding = [0 4 0 0];
l = uilabel(gRe, 'Text', 'File .mat'); l.Layout.Column = [1 2];
edtFile = uieditfield(gRe, 'text', 'Placeholder', 'capture.mat o complete path');
btnBrowse = uibutton(gRe, 'Text', '...', 'ButtonPushedFcn', @(~,~) onBrowse());
btnReanalyze = uibutton(gRe, 'Text', 'Reanalize .mat', ...
    'FontWeight', 'bold', 'BackgroundColor', [0.88 0.97 0.88], ...
    'ButtonPushedFcn', @(~,~) onReanalyze());
btnReanalyze.Layout.Column = [1 2];
chkPaper = uicheckbox(gRe, 'Text', 'Generate figures (replotear)', 'Value', false);
chkPaper.Layout.Column = [1 2];
l = uilabel(gRe, 'Text', ['Export to the folder specified on the tab ' ...
    '"Analysis figure".'], NOTE{:});
l.Layout.Column = [1 2];

% --- Section 3: Physiological Filters ---
gFil = uigridlayout(secPanels(3), [6 2]);
gFil.RowHeight = {24, 26, 26, 26, 50, '1x'};
gFil.ColumnWidth = {'1x', 90};
gFil.Padding = [0 4 0 0];
chkCustom = uicheckbox(gFil, 'Text', 'Use personalized filters', 'Value', false, ...
    'ValueChangedFcn', @(~,~) updateFilterEnable());
chkCustom.Layout.Column = [1 2];
uilabel(gFil, 'Text', 'High-pass HP (Hz)');
edtHP = uieditfield(gFil, 'numeric', 'Value', DEF.fc_hp, 'Limits', [1e-4 Inf], ...
    'ValueDisplayFormat', '%.3f');
uilabel(gFil, 'Text', 'Low-pass RR (Hz)');
edtLP = uieditfield(gFil, 'numeric', 'Value', DEF.lp_rr, 'Limits', [1e-3 Inf], ...
    'ValueDisplayFormat', '%.2f');
uilabel(gFil, 'Text', 'Orden IIR');
edtOrd = uieditfield(gFil, 'numeric', 'Value', DEF.order, 'Limits', [1 12], ...
    'RoundFractionalValues', 'on');
l = uilabel(gFil, 'Text', ['By default (main.m / replotear.m): HP 0.04 Hz, LP 0.8 Hz, ' ...
    'orden 4. Con filtros personalizados el reanálisis no pasa por replotear.m.'], NOTE{:});
l.Layout.Column = [1 2];

% --- Section 4: Diagnosis ---
gDg = uigridlayout(secPanels(4), [1 1]);
gDg.Padding = [0 4 0 0];
tblDiag = uitable(gDg, 'ColumnName', {'Parameter', 'Value'}, ...
    'RowName', {}, 'ColumnWidth', {170, 'auto'}, 'Data', cell(0, 2));

% --- Section 5: Synthetic signals ---
gSyn = uigridlayout(secPanels(5), [1 1]);
gSyn.Padding = [0 4 0 0];
synTabs = uitabgroup(gSyn);
tabGenerate = uitab(synTabs, 'Title', 'Generate');
tabValidate = uitab(synTabs, 'Title', 'Validate');

synFields = {
    'RR',           'RR (breaths/min)',       15,            [eps Inf];
    'HR',           'HR (beats/min)',         70,            [eps Inf];
    'Duration',     'Duration (s)',          60,            [eps Inf];
    'SNR_dB',       'SNR (dB or Inf)',        '30',          [];
    'FreqOffset',   'Residual offset (Hz)',  0,             [-Inf Inf];
    'CenterOffset', 'Initial I/Q center',    '-0.20+0.15i', [];
    'CenterDrift',  'I/Q center drift',      '0',           [];
    'Amplitude',    'I/Q arc radius',        0.45,          [eps Inf];
    'RespAmp_mm',   'Breathing amplitude (mm)', 4,           [0 Inf];
    'HeartAmp_mm',  'Heartbeat amplitude (mm)', 0.3,         [0 Inf];
    'RespHarmonic', 'Respiratory harmonic ratio', 0.2,       [0 Inf];
    'Carrier_Hz',   'Radar carrier (Hz)',     5.94e9,        [eps Inf];
    'Fs_out',       'Baseband rate (Hz)',     100,           [1 Inf];
    'Fs_raw',       'Raw rate (Hz)',          1e6,           [1 Inf];
    'LowIF_Hz',     'Low-IF tone (Hz)',       1e5,           [eps Inf];
    'Seed',         'Seed (optional)',       '',            []
};
gGen = uigridlayout(tabGenerate, [size(synFields,1)+4 2]);
gGen.RowHeight = [{26, 42}, repmat({26},1,size(synFields,1)), {36, 52}];
gGen.ColumnWidth = {'1x', 108};
gGen.RowSpacing = 5;
gGen.Padding = [4 6 4 6];
gGen.Scrollable = 'on';
uilabel(gGen, 'Text', 'Signal mode');
ddSynMode = uidropdown(gGen, 'Items', {'Baseband', 'Low-IF'}, ...
    'ItemsData', {'baseband', 'lowif'}, 'Value', 'baseband', ...
    'ValueChangedFcn', @(~,~) updateSyntheticMode(), 'Tag', 'echo.synthetic.mode');
lblSynMode = uilabel(gGen, 'Text', '', NOTE{:});
lblSynMode.Layout.Column = [1 2];
synEditors = struct();
for k = 1:size(synFields,1)
    name = synFields{k,1};
    initial = synFields{k,3};
    uilabel(gGen, 'Text', synFields{k,2});
    tag = ['echo.synthetic.' name];
    if isnumeric(initial)
        synEditors.(name) = uieditfield(gGen, 'numeric', 'Value', initial, ...
            'Limits', synFields{k,4}, 'ValueDisplayFormat', '%.8g', 'Tag', tag);
    else
        synEditors.(name) = uieditfield(gGen, 'text', 'Value', initial, 'Tag', tag);
    end
end
btnSynGenerate = uibutton(gGen, 'Text', 'Generate and save MAT...', ...
    'FontWeight', 'bold', 'BackgroundColor', [0.85 0.93 1.0], ...
    'ButtonPushedFcn', @(~,~) onGenerateSynthetic(), 'Tag', 'echo.synthetic.generate');
btnSynGenerate.Layout.Column = [1 2];
lblSynFile = uilabel(gGen, 'Text', '', 'WordWrap', 'on', 'Interpreter', 'none');
lblSynFile.Layout.Column = [1 2];

gVal = uigridlayout(tabValidate, [5 2]);
gVal.RowHeight = {42, 26, 36, '1x', 38};
gVal.ColumnWidth = {'1x', 80};
gVal.Padding = [4 6 4 6];
l = uilabel(gVal, 'Text', 'Test the same RR and HR values across seven synthetic conditions.', NOTE{:});
l.Layout.Column = [1 2];
uilabel(gVal, 'Text', 'Captures per condition');
edtSynRep = uieditfield(gVal, 'numeric', 'Value', 20, 'Limits', [1 Inf], ...
    'RoundFractionalValues', 'on', 'Tag', 'echo.synthetic.repetitions');
btnSynValidate = uibutton(gVal, 'Text', 'Run synthetic validation', ...
    'FontWeight', 'bold', 'BackgroundColor', [0.88 0.97 0.88], ...
    'ButtonPushedFcn', @(~,~) onValidateSynthetic(), 'Tag', 'echo.synthetic.validate');
btnSynValidate.Layout.Column = [1 2];
tblSynthetic = uitable(gVal, 'Data', cell(0,6), 'RowName', {}, ...
    'ColumnName', {'Condition', 'RR cov. %', 'HR cov. %', 'RR MAE', 'HR MAE', 'HR >10 bpm'}, ...
    'ColumnWidth', {160, 64, 64, 62, 62, 78}, 'Tag', 'echo.synthetic.results');
tblSynthetic.Layout.Column = [1 2];
l = uilabel(gVal, 'Text', 'MAE uses accepted estimates. See the Log for the full report.', NOTE{:});
l.Layout.Column = [1 2];

% --- Section 6: Ablation ---
gAbl = uigridlayout(secPanels(6), [5 1]);
gAbl.RowHeight = {58, 26, 38, 55, '1x'};
gAbl.Padding = [0 4 0 0];
uilabel(gAbl, 'Text', ['Checks the IDs in data/ against ECHO_samples.xlsx and runs ' ...
    'M1 (evaluation), M2 (common subsets) and M3 (rejection).'], 'WordWrap', 'on');
chkAblFigures = uicheckbox(gAbl, 'Text', 'Generate M3 figures', 'Value', false, ...
    'Tag', 'echo.ablation.figures');
btnAblation = uibutton(gAbl, 'Text', 'Run M1, M2 and M3', ...
    'FontWeight', 'bold', 'BackgroundColor', [0.85 0.93 1.0], ...
    'ButtonPushedFcn', @(~,~) onRunAblation(), 'Tag', 'echo.ablation.run');
uilabel(gAbl, 'Text', 'Running the study updates the three result workbooks in benchmarks/.', NOTE{:});
lblAblResult = uilabel(gAbl, 'Text', '', 'WordWrap', 'on', 'VerticalAlignment', 'top');

% ---------------- Right column (tabs) ----------------------------
gRight = uigridlayout(gMain, [2 1]);
gRight.Layout.Row = 1; gRight.Layout.Column = 3;
gRight.RowHeight = {62, '1x'};
gRight.Padding = [0 8 0 0];

gHead = uigridlayout(gRight, [2 7]);
gHead.ColumnWidth = {230, 230, '1x', 110, 130, 120, 80};
gHead.RowHeight = {32, 20};
gHead.RowSpacing = 2;
gHead.Padding = [4 2 4 2];
lblRR  = uilabel(gHead, 'Text', 'RR: --', 'FontSize', 20, 'FontWeight', 'bold');
lblRR.Layout.Row = 1; lblRR.Layout.Column = 1;
lblRRs = uilabel(gHead, 'Text', '  no data', 'FontColor', [1 1 1], ...
    'BackgroundColor', [0.6 0.6 0.6]);
lblRRs.Layout.Row = 2; lblRRs.Layout.Column = 1;
lblHR  = uilabel(gHead, 'Text', 'HR: --', 'FontSize', 20, 'FontWeight', 'bold');
lblHR.Layout.Row = 1; lblHR.Layout.Column = 2;
lblHRs = uilabel(gHead, 'Text', '  no data', 'FontColor', [1 1 1], ...
    'BackgroundColor', [0.6 0.6 0.6]);
lblHRs.Layout.Row = 2; lblHRs.Layout.Column = 2;
btnSaveRes = uibutton(gHead, 'Text', 'Save results', ...
    'ButtonPushedFcn', @(~,~) onSaveResults());
btnSaveRes.Layout.Row = [1 2]; btnSaveRes.Layout.Column = 5;
btnFigure = uibutton(gHead, 'Text', 'Open in Figure window', ...
    'ButtonPushedFcn', @(~,~) onOpenFigure());
btnFigure.Layout.Row = [1 2]; btnFigure.Layout.Column = 6;
btnClear = uibutton(gHead, 'Text', 'Clear', ...
    'ButtonPushedFcn', @(~,~) onClear());
btnClear.Layout.Row = [1 2]; btnClear.Layout.Column = 7;

tg = uitabgroup(gRight);
tg.Layout.Row = 2; tg.Layout.Column = 1;

tabDash = uitab(tg, 'Title', 'Diagnosis');
gDash = uigridlayout(tabDash, [4 3]);
gDash.RowHeight = {26, '1x', '1x', '1x'};
gDash.Padding = [6 6 6 6];
lblDashTitle = uilabel(gDash, 'Text', 'No data. Capture data or reanalyze a .mat file.', ...
    'FontSize', 14, 'FontWeight', 'bold', 'HorizontalAlignment', 'center');
lblDashTitle.Layout.Row = 1; lblDashTitle.Layout.Column = [1 3];
axs = gobjects(1, 9);
for k = 1:9
    axs(k) = uiaxes(gDash);
    axs(k).Layout.Row = 1 + ceil(k/3);
    axs(k).Layout.Column = mod(k-1, 3) + 1;
end

% ---------------- Tab: Analysis Figures ---------------------------
tabFig = uitab(tg, 'Title', 'Analytical Figures');
gFig = uigridlayout(tabFig, [8 1]);
gFig.RowHeight = {56, 66, 66, 66, 66, 172, 66, '1x'};
gFig.RowSpacing = 6;
try
    gFig.Scrollable = 'on';
catch ME 
end

pOut = uipanel(gFig, 'Title', 'Export Folder (PDF / PNG / FIG)', 'FontWeight', 'bold');
gOut = uigridlayout(pOut, [1 3]);
gOut.ColumnWidth = {'1x', 34, 110};
gOut.Padding = [6 4 6 4];
edtOut = uieditfield(gOut, 'text', 'Value', fullfile(figDir, 'paper_figures'));
btnOutBrowse = uibutton(gOut, 'Text', '...', 'ButtonPushedFcn', @(~,~) onOutBrowse());
btnOutOpen = uibutton(gOut, 'Text', 'Open folder', 'ButtonPushedFcn', @(~,~) onOutOpen());

[stDiag, btnDiag] = makeFigCard(gFig, 'Radar Diagnostics  (plot_diagnostic_radar.m)', ...
    '3x3 diagnostic panel for the chain (same as main.m), in a separate window.', ...
    @(~,~) onFigure('diag'));
[stF2, btnF2] = makeFigCard(gFig, 'Figure 2 - Front-end digital  (plot_figure2_frontend.m)', ...
    'Raw low-IF spectrum, baseband spectrum, I/Q series, and constellation.', ...
    @(~,~) onFigure('f2'));
[stF3, btnF3] = makeFigCard(gFig, 'Figure 3 - I/Q Correction  (plot_figure3_iq_correction.m)', ...
    'Frequency offset compensation and dynamic I/Q centering.', ...
    @(~,~) onFigure('f3'));
[stF4, btnF4] = makeFigCard(gFig, 'Figure 4 - Vital Signs  (plot_figure4_vital_signs.m)', ...
    'Processed waveform, respiratory and cardiac signals and spectra.', ...
    @(~,~) onFigure('f4'));

% Figure 5: The A/B recordings are selected from the benchmarks.xlsx file
pF5 = uipanel(gFig);
gF5 = uigridlayout(pF5, [5 3]);
gF5.ColumnWidth = {'1x', 150, 140};
gF5.RowHeight = {22, 34, 24, 24, 24};
gF5.Padding = [8 4 8 4];
uilabel(gF5, 'Text', 'Figure 5 - Validation / Rejection  (plot_figure5_validation.m)', 'FontWeight', 'bold');
stF5 = uilabel(gF5, 'Text', '');
btnF5 = uibutton(gF5, 'Text', 'Generar', 'FontWeight', 'bold', ...
    'ButtonPushedFcn', @(~,~) onFig5());
btnF5.Layout.Row = [1 2]; btnF5.Layout.Column = 3;
lblF5 = uilabel(gF5, 'Text', ['A (HR accepted) and B (HR rejected) are selected from the sheet' ...
    'Results from the xlsx file (Base_ECHO). Its spectra are obtained from the .mat file using replotear.m.'], ...
    'WordWrap', 'on', 'FontColor', [0.35 0.35 0.35]);
lblF5.Layout.Row = 2; lblF5.Layout.Column = [1 2];
edtXlsx = uieditfield(gF5, 'text', 'Placeholder', 'benchmarks/M1_results_ablation_ECHO.xlsx', ...
    'Editable', 'off');
edtXlsx.Layout.Row = 3; edtXlsx.Layout.Column = 1;
btnXlsxReload = uibutton(gF5, 'Text', '⟳ Recargar', ...
    'ButtonPushedFcn', @(~,~) loadXlsx(edtXlsx.Value));
btnXlsxReload.Layout.Row = 3; btnXlsxReload.Layout.Column = 2;
btnXlsx = uibutton(gF5, 'Text', 'Search xlsx...', 'ButtonPushedFcn', @(~,~) onXlsxBrowse());
btnXlsx.Layout.Row = 3; btnXlsx.Layout.Column = 3;
ddA = uidropdown(gF5, 'Items', {'— load xlsx —'}, 'ItemsData', {''});
ddA.Layout.Row = 4; ddA.Layout.Column = 1;
l = uilabel(gF5, 'Text', 'A · HR accepted'); l.Layout.Row = 4; l.Layout.Column = 2;
btnManA = uibutton(gF5, 'Text', 'Other .mat...', ...
    'ButtonPushedFcn', @(~,~) addManualMat(ddA, 'Recording A (HR accepted)'));
btnManA.Layout.Row = 4; btnManA.Layout.Column = 3;
ddB = uidropdown(gF5, 'Items', {'— load xlsx —'}, 'ItemsData', {''});
ddB.Layout.Row = 5; ddB.Layout.Column = 1;
l = uilabel(gF5, 'Text', 'B · HR rejected'); l.Layout.Row = 5; l.Layout.Column = 2;
btnManB = uibutton(gF5, 'Text', 'Other .mat...', ...
    'ButtonPushedFcn', @(~,~) addManualMat(ddB, 'Recording B (HR rejected)'));
btnManB.Layout.Row = 5; btnManB.Layout.Column = 3;

[stF6, btnF6] = makeFigCard(gFig, 'Figure 6 - Performance and Ablation  (plot_figura6.m)', ...
    ['Standalone script: reads benchmarks/ECHO_ablation_results*.xlsx and exports to ' ...
    'figures/paper_figures.'], ...
    @(~,~) onFigure('f6'));

uilabel(gFig, 'Text', ['The figures open in separate windows, and each function exports them ' ...
    'automatically (vector PDF, 600 dpi PNG, and .fig).'], ...
    'FontAngle', 'italic', 'FontColor', [0.4 0.4 0.4], 'VerticalAlignment', 'top');

tabLog = uitab(tg, 'Title', 'Log');
gLog = uigridlayout(tabLog, [1 1]);
txtLog = uitextarea(gLog, 'Editable', 'off', 'FontName', 'Consolas', 'Value', {''});

tabCfg = uitab(tg, 'Title', 'Configuration (cfg)');
gCfg = uigridlayout(tabCfg, [1 1]);
tblCfg = uitable(gCfg, 'ColumnName', {'Field', 'Value'}, 'RowName', {}, ...
    'ColumnWidth', {220, 'auto'}, 'Data', cell(0, 2));

lblStatus = uilabel(gMain, 'Text', 'Ready.', 'FontColor', [0.25 0.25 0.25]);
lblStatus.Layout.Row = 2; lblStatus.Layout.Column = [2 3];

busyButtons = [btnCapture, btnBrowse, btnReanalyze, btnSaveCap, ...
    btnSaveRes, btnFigure, btnClear, btnOutBrowse, btnOutOpen, ...
    btnDiag, btnF2, btnF3, btnF4, btnF5, btnF6, btnManA, btnManB, ...
    btnXlsx, btnXlsxReload, btnSynGenerate, btnSynValidate, btnAblation];

showSection(1);
updateSyntheticMode();
updateFilterEnable();
updateActionEnable();
checkDependencies();
loadXlsx('');% attempts to load the most recent xlsx file from benchmarks/, as said in the
% introduction, run first ablation study. (more info in READ.me)

if nargout > 0
    varargout{1} = fig;
end

% ========================================================================
% CALLBACKS
% ========================================================================
    function updateSyntheticMode()
        lowIF = strcmp(ddSynMode.Value, 'lowif');
        synEditors.Fs_raw.Enable = onoff(lowIF);
        synEditors.LowIF_Hz.Enable = onoff(lowIF);
        if lowIF
            lblSynMode.Text = 'Low-IF MAT files can be loaded in Reanalysis and may be large.';
        else
            lblSynMode.Text = 'Baseband MAT files contain I/Q for direct use with the estimator.';
        end
    end

    function onGenerateSynthetic()
        mode = ddSynMode.Value;
        try
            options = readSyntheticOptions(mode);
        catch ME
            showError('Synthetic signal options', ME);
            return;
        end

        [name, folder] = uiputfile({'*.mat', 'MATLAB data (*.mat)'}, ...
            'Save synthetic capture', fullfile(projectDir, ['synthetic_' mode '.mat']));
        if isequal(name, 0), return; end
        file = fullfile(folder, name);

        setBusy(true, 'Generating synthetic capture...');
        cleanupBusy = onCleanup(@() finishBusy()); 
        try
            showProgress('Synthetic signals', 'Generating and saving I/Q...');
            generated = runLogged(@() generate_synthetic_iq( ...
                options{:}, 'Mode', mode, 'OutFile', file), 3);
            sampleCount = numel(generated{1});
            cfg = generated{2};
            truth = generated{3};
            clear generated
            if ~isfile(file)
                error('ECHO:SyntheticSaveFailed', 'The generator did not save the MAT file.');
            end
            lblSynFile.Text = sprintf('Saved %s\nRR %.1f | HR %.1f', ...
                name, truth.RR_bpm, truth.HR_bpm);
            if strcmp(mode, 'lowif')
                edtFile.Value = file;
            end
            appendLog(sprintf('Synthetic %s: %d samples at %.8g Hz | RR %.2f | HR %.2f\n%s', ...
                mode, sampleCount, cfg.fs, truth.RR_bpm, truth.HR_bpm, file));
            setStatus('Synthetic capture saved.');
        catch ME
            showError('Synthetic signal generation', ME);
        end
    end

    function options = readSyntheticOptions(mode)
        options = cell(1, 2*size(synFields,1));
        for idx = 1:size(synFields,1)
            name = synFields{idx,1};
            value = synEditors.(name).Value;
            switch name
                case 'Seed'
                    if isempty(strtrim(value))
                        value = [];
                    else
                        value = str2double(value);
                        validateattributes(value, {'double'}, ...
                            {'real', 'finite', 'integer', '>=', 0, '<=', 2^32-1}, ...
                            'Synthetic signals', 'Seed');
                    end
                case 'SNR_dB'
                    value = str2double(value);
                    if ~isreal(value) || isnan(value) || value == -Inf
                        error('ECHO:InvalidSyntheticSNR', 'SNR must be a real number or Inf.');
                    end
                case {'CenterOffset', 'CenterDrift'}
                    value = str2double(value);
                    if ~isfinite(value)
                        error('ECHO:InvalidSyntheticCenter', ...
                            'Enter %s as a number such as 0.3-0.1i.', name);
                    end
                otherwise
                    validateattributes(value, {'double'}, {'scalar', 'real', 'finite'}, ...
                        'Synthetic signals', name);
            end
            options(2*idx-1:2*idx) = {name, value};
        end
        fs = synEditors.Fs_out.Value;
        if strcmp(mode, 'lowif')
            fs = synEditors.Fs_raw.Value;
            if synEditors.LowIF_Hz.Value >= fs/2
                error('ECHO:InvalidSyntheticLowIF', 'The low-IF tone must be below half the raw sample rate.');
            end
        end
        if round(fs*synEditors.Duration.Value) < 1
            error('ECHO:InvalidSyntheticDuration', 'The duration and sample rate must yield at least one sample.');
        end
    end

    function onValidateSynthetic()
        repetitions = edtSynRep.Value;
        setBusy(true, 'Running synthetic validation...');
        cleanupBusy = onCleanup(@() finishBusy()); 
        try
            validateattributes(repetitions, {'double'}, {'scalar','finite','integer','positive'});
            showProgress('Synthetic validation', ...
                sprintf('Processing %d captures per condition...', repetitions));
            out = runLogged(@() validate_with_synthetic(repetitions), 1);
            result = out{1};
            values = [100*[result.CoverageRR].', 100*[result.CoverageHR].', ...
                [result.MAE_RR].', [result.MAE_HR].', [result.GrossHR].'];
            tblSynthetic.Data = [{result.Condition}.', num2cell(round(values, 2))];
            setStatus('Synthetic validation complete.');
        catch ME
            showError('Synthetic validation', ME);
        end
    end

    function onRunAblation()
        choice = uiconfirm(fig, ['The workflow reprocesses the matched captures in data/ ' ...
            'and updates the M1, M2 and M3 workbooks. Run the study?'], 'Ablation study', ...
            'Options', {'Run', 'Cancel'}, 'DefaultOption', 2, 'CancelOption', 2);
        if ~strcmp(choice, 'Run'), return; end

        makeFigures = chkAblFigures.Value;
        setBusy(true, 'Running M1, M2 and M3...');
        cleanupBusy = onCleanup(@() finishBusy()); 
        try
            lblAblResult.Text = '';
            showProgress('Ablation study', 'Checking inputs and running M1, M2 and M3...');
            out = runLogged(@() reproduce_ablation_ECHO(makeFigures), 1);
            files = out{1};
            appendLog({['M1: ' char(files.M1)]; ['M2: ' char(files.M2)]; ['M3: ' char(files.M3)]});
            lblAblResult.Text = 'M1, M2 and M3 completed. Workbook paths are listed in the Log.';
            loadXlsx(files.M1);
            setStatus('Ablation and rejection analyses complete.');
        catch ME
            showError('Ablation study', ME);
        end
    end

    function onCapture()
        sel = uiconfirm(fig, ['cw.m will be run using the settings defined in that file. ' ...
            'The interface will remain locked until the capture is complete ' ...
            '(TX stabilization + capture). Continue?'], 'New capture', ...
            'Options', {'Capture', 'Cancel'}, 'DefaultOption', 1, 'CancelOption', 2);
        if ~strcmp(sel, 'Capture'), return; end

        filt = readFilters();
        if isempty(filt), return; end

        setBusy(true, 'Capturing with cw.m (see command window)...');
        showProgress('Capture in progress', 'RUnning cw.m...');
        cleanupBusy = onCleanup(@() finishBusy()); 

        appendLog(sprintf('\n===== NEW CAPTURE %s =====', datestr(now, 'yyyy-mm-dd HH:MM:SS')));
        try
            out = runLogged(@() cw(), 2);
        catch ME
            showError('Error in cw.m', ME);
            return;
        end
        rx = out{1}; cfg = out{2};

        if isempty(rx)
            closeProgress();
            uialert(fig, 'cw.m did not generate any samples.', 'Empty capture');
            return;
        end

        S = resetState(S);
        S.rx = rx; S.cfg = cfg; S.source = 'Live capture';
        updateCfgTable();
        updateActionEnable();

        % AUto save
        if chkAutoSave.Value
            f = fullfile(defaultMatDir(), ['echo_' datestr(now, 'yyyymmdd_HHMMSS') '.mat']);
            showProgress('Live capture', 'Saving capture...');
            if saveCapture(f)
                S.file = f;
                edtFile.Value = f;
            end
        end

        if isfield(cfg, 'overruns') && cfg.overruns > 0
            closeProgress();
            sel = uiconfirm(fig, sprintf(['The capture had %d overruns. main.m does not process it. ' ...
                'because there are missing samples and the phase is no longer continuous.'], cfg.overruns), ...
                'Detected overruns', 'Icon', 'warning', ...
                'Options', {'Do not process', 'Process in the same way'}, ...
                'DefaultOption', 1, 'CancelOption', 1);
            if ~strcmp(sel, 'Process in the same way')
                setStatus(sprintf('Capture with %d overruns: not processed.', cfg.overruns));
                return;
            end
        end

        showProgress('Procesando', 'frontend_dsp + processing_vital_signs...');
        try
            runPipeline(filt);
        catch ME
            showError('Processing Error', ME);
            return;
        end
        refreshAll();
        setStatus('Processed capture.');
    end

    function onBrowse()
        startDir = defaultMatDir();
        if ~isfolder(startDir), startDir = pwd; end
        [f, p] = uigetfile({'*.mat', 'ECHO captures (*.mat)'}, ...
            'Select a capture', startDir);
        figure(fig);
        if isequal(f, 0), return; end
        edtFile.Value = fullfile(p, f);
    end

    function onReanalyze()
        file = strtrim(edtFile.Value);
        if isempty(file)
            onBrowse();
            file = strtrim(edtFile.Value);
            if isempty(file), return; end
        end
        if ~isfile(file)
            alt = fullfile(defaultMatDir(), file);
            if isfile(alt)
                file = alt;
            else
                uialert(fig, sprintf('The file was not found:\n%s', file), 'File');
                return;
            end
        end

        filt = readFilters();
        if isempty(filt), return; end

        setBusy(true, 'Reanalysing...');
        showProgress('Reanalysis', 'Cargando captura...');
        cleanupBusy = onCleanup(@() finishBusy()); 

        appendLog(sprintf('\n===== REANÁLISIS %s =====\n%s', ...
            datestr(now, 'yyyy-mm-dd HH:MM:SS'), file));

        try
            [rx, cfg] = loadCapture(file);
        catch ME
            showError('Error loading the .mat file', ME);
            return;
        end
        S = resetState(S);
        S.rx = rx; S.cfg = cfg; S.file = file;

        try
            if filt.custom
                % Personalized filters
                showProgress('Reanalysis', 'Procesando con filtros personalizados...');
                S.source = 'Reanalysis (filtros personalizados)';
                runPipeline(filt);
            else
                % Default filters
                genPaper = chkPaper.Value;
                if genPaper && ~exist('plot_figure2_frontend', 'file')
                    appendLog('NOTICE: plot_figure2_frontend.m is not in the path; figures for the paper are not generated.');
                    genPaper = false;
                end
                showProgress('Reanalysis', 'Executing replotear.m...');
                S.source = 'Reanalysis (replotear.m)';
                out = runLogged(@() replotear(file, false, genPaper, paperDir()), 4);
                [S.rpm, S.bpm, S.info, S.front_info] = out{:};
                S.iq = getf(S.info, 'iq_before_offset', []);
                S.Fs = getf(S.info, 'Fs', NaN);
            end
        catch ME
            showError('Error in the reanalysis', ME);
            return;
        end
        refreshAll();
        setStatus(['Reanalysis Complete: ' file]);
    end

    function onSaveCapture()
        if isempty(S.rx), return; end
        d = defaultMatDir();
        if ~isfolder(d), d = pwd; end
        [f, p] = uiputfile('*.mat', 'Save capture', ...
            fullfile(d, ['echo_' datestr(now, 'yyyymmdd_HHMMSS') '.mat']));
        figure(fig);
        if isequal(f, 0), return; end
        setBusy(true, 'Saving capture...');
        c = onCleanup(@() setBusy(false)); 
        if saveCapture(fullfile(p, f))
            S.file = fullfile(p, f);
            edtFile.Value = S.file;
        end
    end

    function onSaveResults()
        if isempty(S.info), return; end
        [~, base] = fileparts(S.file);
        if isempty(base), base = ['echo_' datestr(now, 'yyyymmdd_HHMMSS')]; end
        [f, p] = uiputfile({'*.mat', 'MAT (*.mat)'; '*.csv', 'Summary CSV (*.csv)'}, ...
            'Save results', fullfile(pwd, [base '_results.mat']));
        figure(fig);
        if isequal(f, 0), return; end
        out = fullfile(p, f);
        try
            [~, ~, ext] = fileparts(out);
            if strcmpi(ext, '.csv')
                T = cell2table(diagRows(), 'VariableNames', {'Parameters', 'Value'});
                writetable(T, out);
            else
                rpm = S.rpm; bpm = S.bpm; info = S.info;
                front_info = S.front_info; cfg = S.cfg;
                source = S.source; source_file = S.file;
                filters = readFilters();
                save(out, 'rpm', 'bpm', 'info', 'front_info', 'cfg', ...
                    'source', 'source_file', 'filters');
            end
            setStatus(['Results saved in ' out]);
        catch ME
            showError('The results could not be saved', ME);
        end
    end

    function onOpenFigure()
        if isempty(S.info), return; end
        f = figure('Name', 'Radar Vital Signs Diagnosis', ...
            'Units', 'normalized', 'Position', [0.04 0.06 0.92 0.86]);
        a = gobjects(1, 9);
        for k = 1:9, a(k) = subplot(3, 3, k, 'Parent', f); end
        plotDashboard(a, S.rx, S.cfg, S.iq, S.Fs, S.rpm, S.bpm, S.info);
        sgtitle(f, dashTitle(), 'FontWeight', 'bold', 'FontSize', 13);
    end

    function onClear()
        S = resetState(S);
        S.rx = []; S.cfg = []; S.file = ''; S.source = '';
        for k = 1:9, cla(axs(k), 'reset'); title(axs(k), ''); end
        lblDashTitle.Text = 'No data. Capture data or reanalyze a .mat file..';
        tblDiag.Data = cell(0, 2);
        tblCfg.Data = cell(0, 2);
        setResultLabels();
        updateActionEnable();
        setStatus('Ready.');
    end

% ========================================================================
% ANALYSIS FIGURE (src/figures)
% ========================================================================
    function [st, btn] = makeFigCard(parent, ttl, desc, cb)
        p = uipanel(parent);
        g = uigridlayout(p, [2 3]);
        g.ColumnWidth = {'1x', 210, 140};
        g.RowHeight = {22, 22};
        g.Padding = [8 4 8 4];
        uilabel(g, 'Text', ttl, 'FontWeight', 'bold');
        st = uilabel(g, 'Text', '');
        btn = uibutton(g, 'Text', 'Generar', 'FontWeight', 'bold', 'ButtonPushedFcn', cb);
        btn.Layout.Row = [1 2]; btn.Layout.Column = 3;
        d = uilabel(g, 'Text', desc, 'WordWrap', 'on', 'FontColor', [0.35 0.35 0.35]);
        d.Layout.Row = 2; d.Layout.Column = [1 2];
    end

    function onFigure(id)
        switch id
            case 'diag'
                runFigure('Radar Diagnostics', @() plot_diagnostic_radar( ...
                    S.rx, S.cfg, S.iq, S.Fs, S.rpm, S.bpm, S.info));
            case 'f2'
                d = paperDir();
                runFigure('Figure 2', @() plot_figure2_frontend( ...
                    S.rx, S.cfg, S.iq, S.Fs, S.front_info, d));
            case 'f3'
                d = paperDir();
                runFigure('Figure 3', @() plot_figure3_iq_correction(S.info, d));
            case 'f4'
                d = paperDir();
                runFigure('Figure 4', @() plot_figure4_vital_signs(S.rpm, S.bpm, S.info, d));
            case 'f6'
                runFigure('Figure 6', @() runScriptIsolated(fullfile(figDir, 'plot_figura6.m')));
        end
    end

    function runFigure(name, fn)
        setBusy(true, ['Generanting ' name '...']);
        showProgress('Analytical Figures', ['Generating and Exporting ' name '...']);
        cleanupBusy = onCleanup(@() finishBusy()); 
        appendLog(sprintf('\n===== %s (%s) =====', upper(name), datestr(now, 'HH:MM:SS')));
        try
            runLogged(fn, 0);
        catch ME
            showError(['Error in ' name], ME);
            return;
        end
        setStatus([name ' generated.']);
    end

    function onFig5()
        fA = ddA.Value; fB = ddB.Value;
        if isempty(fA) || isempty(fB)
            uialert(fig, 'Select recordings A and B (from the xlsx file or using "Another .mat...").', 'Figura 5');
            return;
        end
        setBusy(true, 'Preparing Figure 5...');
        cleanupBusy = onCleanup(@() finishBusy()); 
        appendLog(sprintf('\n===== FIGURE 5 (%s) =====', datestr(now, 'HH:MM:SS')));
        appendLog(sprintf('A: %s\nB: %s', fA, fB));
        try
            [rpmA, bpmA, infoA] = analyzeFile(fA, 'A');
            [rpmB, bpmB, infoB] = analyzeFile(fB, 'B');
        catch ME
            showError('Figure 5', ME);
            return;
        end
        if ~isfinite(bpmA)
            closeProgress();
            uialert(fig, sprintf(['Record A does not have an accepted HR when reprocessed ' ...
                '(HR = NaN). Choose another one.']), 'Figure 5');
            return;
        end
        if ~(isnan(bpmB) && getf(infoB, 'hr_low_confidence', false) && ...
                isfinite(getf(infoB, 'hr_candidate_bpm', NaN)))
            closeProgress();
            uialert(fig, ['Record B should show HR as rejected (NaN) and a ' ...
                'Low-trust candidate. Choose another one.'], 'Figura 5');
            return;
        end
        showProgress('Analytical Figures', 'Generating and Exporting Figure 5...');
        d = paperDir();
        try
            runLogged(@() plot_figure5_validation(rpmA, bpmA, infoA, ...
                rpmB, bpmB, infoB, d), 0);
        catch ME
            showError('Error in Figura 5', ME);
            return;
        end
        setStatus('Figure 5 generated.');
    end

    function [rpm, bpm, info] = analyzeFile(file, label)
        file = resolveMat(file);
        if isempty(file), error('The .mat file for the recording %s was not found.', label); end
        showProgress('Figure 5', sprintf('Analyzing recording %s with replotear.m...', label));
        out = runLogged(@() replotear(file, false, false, []), 3);
        [rpm, bpm, info] = out{:};
    end

    function f = resolveMat(name)
        f = '';
        name = strtrim(char(name));
        if isempty(name), return; end
        [~, n, e] = fileparts(name);
        if isempty(e), e = '.mat'; end
        cands = {name, [name '.mat'], fullfile(defaultMatDir(), [n e]), ...
            fullfile(projectDir, 'mats_files', [n e]), fullfile(scriptDir, [n e])};
        for c = 1:numel(cands)
            if isfile(cands{c}), f = cands{c}; return; end
        end
    end

    function onXlsxBrowse()
        d = fullfile(projectDir, 'benchmarks');
        if ~isfolder(d), d = projectDir; end
        [f, p] = uigetfile({'*.xlsx;*.xls', 'Excel (*.xlsx, *.xls)'}, 'ECHO Results Book', d);
        figure(fig);
        if ~isequal(f, 0), loadXlsx(fullfile(p, f)); end
    end

    function loadXlsx(file)
        if isempty(file)
            file = fullfile(projectDir, 'benchmarks', 'M1_results_ablation_ECHO.xlsx');
            if ~isfile(file)
                appendLog('Figure 5: benchmarks/M1_results_ablation_ECHO.xlsx was not found.');
                return;
            end
        end
        try
            C = readcell(file, 'Sheet', 'Resultados');
            H = strtrim(string(C(1, :)));
            C = C(2:end, :);
            vc = find(H == "Variante", 1);
            if ~isempty(vc)
                C = C(strtrim(string(C(:, vc))) == "Base_ECHO", :);
                if isempty(C), error('No Base_ECHO rows were found in Resultados.'); end
            end
            hc = find(H == "HR_bpm", 1);
            if isempty(hc), error('The HR_bpm column was not found in the results.'); end
            rc = find(H == "HR_real", 1);
            sc = find(H == "Estado_HR", 1);
            cc = find(H == "hr_candidate_bpm", 1);
            fc = findFileColumn(H, C);
            if isempty(fc)
                error(['No column with the name .mat was found in Results. ' ...
                    '(e.g., File). Use "Other .mat...".']);
            end
            itA = {}; dA = {}; itB = {}; dB = {};
            for r = 1:size(C, 1)
                nm = cellText(C{r, fc});
                if isempty(nm), continue; end
                [~, short] = fileparts(nm);
                hr = cellNum(C{r, hc});
                ref = NaN; if ~isempty(rc), ref = cellNum(C{r, rc}); end
                if isfinite(hr)
                    itA{end+1} = sprintf('%s  |  HR %.1f bpm  (ref %s)', short, hr, num(ref, '%.1f'));
                    dA{end+1} = nm;
                elseif (isempty(sc) || strcmpi(cellText(C{r, sc}), 'RECHAZADA_BAJA_CONFIANZA')) && ...
                        (isempty(cc) || isfinite(cellNum(C{r, cc})))
                    itB{end+1} = sprintf('%s  |  HR rejected  (ref %s)', short, num(ref, '%.1f'));
                    dB{end+1} = nm;
                end
            end
            fillDropdown(ddA, itA, dA);
            fillDropdown(ddB, itB, dB);
            edtXlsx.Value = file;
            appendLog(sprintf('Figure 5: Uploaded xlsx (%d accepted, %d rejected): %s', ...
                numel(dA), numel(dB), file));
        catch ME
            appendLog(['Figure 5: ' ME.message]);
            if isvalid(fig) && strcmp(fig.Visible, 'on') && ~isempty(edtXlsx.Value)
                uialert(fig, ME.message, 'xlsx');
            end
            edtXlsx.Value = file;
        end
    end

    function fillDropdown(dd, items, data)
        if isempty(items)
            items = {'— no entries in the xlsx file —'}; data = {''};
        end
        dd.ItemsData = {};
        dd.Items = items;
        dd.ItemsData = data;
        dd.Value = data{1};
    end

    function addManualMat(dd, ttl)
        d = defaultMatDir();
        if ~isfolder(d), d = pwd; end
        [f, p] = uigetfile({'*.mat', 'Captures ECHO (*.mat)'}, ttl, d);
        figure(fig);
        if isequal(f, 0), return; end
        full = fullfile(p, f);
        items = dd.Items; data = dd.ItemsData;
        if isscalar(data) && isempty(data{1}), items = {}; data = {}; end
        items{end+1} = ['(manual) ' f];
        data{end+1} = full;
        fillDropdown(dd, items, data);
        dd.Value = full;
    end

    function d = paperDir()
        d = strtrim(edtOut.Value);
        if isempty(d)
            d = fullfile(figDir, 'paper_figures');
            edtOut.Value = d;
        end
        if ~isfolder(d), mkdir(d); end
    end

    function onOutBrowse()
        d = uigetdir(paperDir(), 'Figure Export Folder');
        figure(fig);
        if ~isequal(d, 0), edtOut.Value = d; end
    end

    function onOutOpen()
        d = paperDir();
        if ispc
            winopen(d);
        elseif ismac
            system(['open "' d '"']);
        else
            system(['xdg-open "' d '" &']);
        end
    end

    function updateFigureStatus()
        hasInfo = ~isempty(S.info);
        hasRaw  = hasInfo && ~isempty(S.rx) && ~isempty(S.cfg) && ~isempty(S.iq);
        hasFront = hasRaw && ~isempty(S.front_info);
        setCard(stDiag, btnDiag, hasFn('plot_diagnostic_radar'), hasRaw, 'Requires analyzed data');
        setCard(stF2, btnF2, hasFn('plot_figure2_frontend'), hasFront, 'Requires analyzed data');
        setCard(stF3, btnF3, hasFn('plot_figure3_iq_correction'), hasInfo, 'Requires analysis');
        setCard(stF4, btnF4, hasFn('plot_figure4_vital_signs'), hasInfo, 'Requires analysis');
        setCard(stF5, btnF5, hasFn('plot_figure5_validation'), true, '');
        setCard(stF6, btnF6, isfile(fullfile(figDir, 'plot_figura6.m')), true, '');
    end
    function ok = hasFn(name)
        % true if the function/script is in the MATLAB path as an .m file
        ok = exist(name, 'file') == 2;
    end
    function setCard(st, btn, fileOk, ready, needMsg)
        if ~fileOk
            st.Text = 'File not found'; st.FontColor = [0.75 0.2 0.2];
            btn.Enable = 'off';
        elseif ~ready
            st.Text = needMsg; st.FontColor = [0.5 0.5 0.5];
            btn.Enable = 'off';
        else
            st.Text = 'Available'; st.FontColor = [0.15 0.55 0.25];
            btn.Enable = 'on';
        end
    end

% ========================================================================
% LATERAL PANEL
% ========================================================================
    function toggleSection(k)
        if sideOpen && activeSec == k
            collapseSide();
        else
            showSection(k);
        end
    end

    function showSection(k)
        set(secPanels, 'Visible', 'off');
        secPanels(k).Visible = 'on';
        lblSideTitle.Text = secTitles{k};
        set(barBtns, 'BackgroundColor', COL_BAR);
        barBtns(k).BackgroundColor = COL_ACT;
        pSide.Visible = 'on';
        gMain.ColumnWidth = {48, SIDE_W, '1x'};
        activeSec = k;
        sideOpen = true;
    end

    function collapseSide()
        pSide.Visible = 'off';
        gMain.ColumnWidth = {48, 0, '1x'};
        set(barBtns, 'BackgroundColor', COL_BAR);
        sideOpen = false;
    end

% ========================================================================
% PROCESSING
% ========================================================================
    function runPipeline(filt)
        out = runLogged(@() frontend_dsp(S.rx, S.cfg), 3);
        [iq, Fs, front_info] = out{:};
        if isempty(iq) || ~isfinite(Fs) || Fs <= 0
            error('frontend_dsp returned invalid output.');
        end
        if filt.lp_rr >= Fs/2 || filt.fc_hp >= Fs/2
            error('The cutoff frequencies must be less than Fs/2 = %.1f Hz.', Fs/2);
        end

        dur_s = numel(iq)/Fs;
        if dur_s < 25
            appendLog(sprintf(['NOTICE: Solo recording %.1f s with HP %.2f Hz. For ' ...
                'For stable RR/HR estimates, ~30 seconds is recommended.'], dur_s, filt.fc_hp));
        end
        appendLog(sprintf('Physiological filter: HP %.3f Hz, LP RR %.2f Hz, order %d, duration %.1f s.', ...
            filt.fc_hp, filt.lp_rr, filt.order, dur_s));

        dHP = designfilt('highpassiir', 'FilterOrder', filt.order, ...
            'HalfPowerFrequency', filt.fc_hp, 'SampleRate', Fs);
        dLP_rr = designfilt('lowpassiir', 'FilterOrder', filt.order, ...
            'HalfPowerFrequency', filt.lp_rr, 'SampleRate', Fs);

        out = runLogged(@() processing_vital_signs(iq, Fs, dHP, dLP_rr), 3);
        [rpm, bpm, info] = out{:};

        info.lowif_nominal_hz       = front_info.nominal_hz;
        info.lowif_measured_hz      = front_info.measured_hz;
        info.lowif_offset_hz        = front_info.offset_hz;
        info.lowif_contrast_db      = front_info.contrast_db;
        info.lowif_exceeded_2khz    = front_info.exceeded_2khz;
        info.lowif_mix_frequency_hz = front_info.mix_frequency_hz;

        S.iq = iq; S.Fs = Fs; S.front_info = front_info;
        S.rpm = rpm; S.bpm = bpm; S.info = info;
    end

    function out = runLogged(fn, nout)
        oldDiary = get(0, 'Diary');
        oldFile  = get(0, 'DiaryFile');
        tmp = [tempname '.log'];
        diary('off');
        diary(tmp);
        out = cell(1, nout);
        err = [];
        try
            if nout == 0
                fn();
            else
                [out{:}] = fn();
            end
        catch ME
            err = ME;
        end
        diary('off');
        if isfile(tmp)
            try
                appendLog(splitlines(fileread(tmp)));
            catch ME 
            end

            delete(tmp);
        end
        if strcmpi(oldDiary, 'on')
            diary(oldFile);
        end
        if ~isempty(err), rethrow(err); end
    end

    function [rx, cfg] = loadCapture(file)
        W = whos('-file', file);
        vars = {W.name};
        if ismember('rx_continuous', vars)
            L = load(file, 'rx_continuous', 'cfg'); rx = L.rx_continuous;
        elseif ismember('rx', vars)
            L = load(file, 'rx', 'cfg'); rx = L.rx;
        else
            error('The file does not contain either rx_continuous or rx.');
        end
        if ~isfield(L, 'cfg')
            error('The file does not contain a cfg file.');
        end
        cfg = L.cfg;
        if ~isfield(cfg, 'fs') || ~isfield(cfg, 'tx_tone_hz')
            error('The cfg file must contain fs and tx_tone_hz.');
        end
    end

    function ok = saveCapture(f)
        ok = false;
        try
            d = fileparts(f);
            if ~isempty(d) && ~isfolder(d), mkdir(d); end
            rx_continuous = S.rx; cfg = S.cfg;
            save(f, 'rx_continuous', 'cfg', '-v7.3');
            appendLog(['Capture saved in ' f]);
            setStatus(['Capture saved in ' f]);
            ok = true;
        catch ME
            showError('No se pudo guardar la captura', ME);
        end
    end

% ========================================================================
% INTERFACE UPDATE
% ========================================================================
    function refreshAll()
        setResultLabels();
        plotDashboard(axs, S.rx, S.cfg, S.iq, S.Fs, S.rpm, S.bpm, S.info);
        lblDashTitle.Text = dashTitle();
        tblDiag.Data = diagRows();
        updateCfgTable();
        updateActionEnable();
        tg.SelectedTab = tabDash;
    end

    function setResultLabels()
        if isempty(S.info)
            lblRR.Text = 'RR: --'; lblHR.Text = 'HR: --';
            setLamp(lblRRs, 'no data', [0.6 0.6 0.6]);
            setLamp(lblHRs, 'no data', [0.6 0.6 0.6]);
            return;
        end
        [v, st, c] = vitalStatus(S.rpm, S.info, 'rr', 'rpm');
        lblRR.Text = ['RR: ' v]; setLamp(lblRRs, st, c);
        [v, st, c] = vitalStatus(S.bpm, S.info, 'hr', 'bpm');
        lblHR.Text = ['HR: ' v]; setLamp(lblHRs, st, c);
    end

    function setLamp(h, txt, color)
        h.Text = ['  ' txt];
        h.BackgroundColor = color;
    end

    function t = dashTitle()
        rr_txt = 'NO DET.'; if isfinite(S.rpm), rr_txt = sprintf('%.1f rpm', S.rpm); end
        hr_txt = 'NO DET.'; if isfinite(S.bpm), hr_txt = sprintf('%.1f bpm', S.bpm); end
        t = sprintf('Radar | RR %s | HR %s | |c|/R %.2f | arc %.2f rad', rr_txt, hr_txt, ...
            getf(S.info, 'center_offset_ratio', NaN), getf(S.info, 'arc_span_rad', NaN));
    end

    function rows = diagRows()
        I = S.info; C = S.cfg; F = S.front_info;
        if isempty(F), F = struct(); end
        dur = NaN;
        if ~isempty(S.rx) && ~isempty(C), dur = numel(S.rx)/C.fs; end
        rows = {
            'Source',                   S.source
            'File',                  S.file
            'Capture duration (s)',     num(dur, '%.1f')
            'Fs base band (Hz)',       num(S.Fs, '%.1f')
            'Overruns',                 num(getf(C, 'overruns', NaN), '%d')
            'Incomplete blocks',      num(getf(C, 'n_incomplete_blocks', NaN), '%d')
            'Saturation (%)',           num(getf(C, 'saturation', NaN), '%.4f')
            'Global peak |rx|',         num(getf(C, 'peak_global', NaN), '%.3f')
            'Measured Low-IF tone (Hz)',  num(getf(F, 'measured_hz', NaN), '%.2f')
            'Offset Low-IF (Hz)',       num(getf(F, 'offset_hz', NaN), '%+.2f')
            'Tone Contrast (dB)',      num(getf(F, 'contrast_db', NaN), '%.1f')
            '|c|/R',                    num(getf(I, 'center_offset_ratio', NaN), '%.3f')
            'Arc (rad)',               num(getf(I, 'arc_span_rad', NaN), '%.3f')
            'Offset carrier (Hz)',    num(getf(I, 'carrier_offset_hz', NaN), '%.4f')
            'RR candidate (rpm)',       num(getf(I, 'rr_candidate_rpm', NaN), '%.1f')
            'RR prominence',           num(getf(I, 'rr_prominence', NaN), '%.2f')
            'HR candidate (bpm)',       num(getf(I, 'hr_candidate_bpm', NaN), '%.1f')
            'HR prominence',           num(getf(I, 'hr_prominence', NaN), '%.2f')
            'HR Windows Agreement (%)',  num(100*getf(I, 'hr_agreement', NaN), '%.0f')
            'HR autocorrelation (bpm)', num(getf(I, 'hr_autocorr_bpm', NaN), '%.1f')
            };
    end

    function updateCfgTable()
        if isempty(S.cfg), tblCfg.Data = cell(0, 2); return; end
        fn = fieldnames(S.cfg);
        data = cell(numel(fn), 2);
        for k = 1:numel(fn)
            v = S.cfg.(fn{k});
            data{k, 1} = fn{k};
            if ischar(v) || isstring(v)
                data{k, 2} = char(v);
            elseif (isnumeric(v) || islogical(v)) && isscalar(v)
                data{k, 2} = num2str(v, 8);
            else
                data{k, 2} = sprintf('[%s %s]', strjoin(string(size(v)), 'x'), class(v));
            end
        end
        tblCfg.Data = data;
    end

    function filt = readFilters()
        filt.custom = chkCustom.Value;
        if filt.custom
            filt.fc_hp = edtHP.Value; filt.lp_rr = edtLP.Value; filt.order = edtOrd.Value;
        else
            filt.fc_hp = DEF.fc_hp; filt.lp_rr = DEF.lp_rr; filt.order = DEF.order;
        end
        if filt.fc_hp >= filt.lp_rr
            uialert(fig, 'The HP frequency must be lower than the LP breathing frequency.', 'Filters');
            filt = [];
        end
    end

    function updateFilterEnable()
        st = onoff(chkCustom.Value);
        edtHP.Enable = st; edtLP.Enable = st; edtOrd.Enable = st;
        chkPaper.Enable = onoff(~chkCustom.Value);
    end

    function updateActionEnable()
        btnSaveCap.Enable = onoff(~isempty(S.rx));
        btnSaveRes.Enable = onoff(~isempty(S.info));
        btnFigure.Enable  = onoff(~isempty(S.info));
        hasGenerator = hasFn('generate_synthetic_iq');
        btnSynGenerate.Enable = onoff(hasGenerator);
        btnSynValidate.Enable = onoff(hasGenerator && hasFn('validate_with_synthetic'));
        btnAblation.Enable = onoff(hasFn('reproduce_ablation_ECHO'));
        updateFigureStatus();
    end

    function setBusy(tf, msg)
        if tf
            set(busyButtons, 'Enable', 'off');
            fig.Pointer = 'watch';
            if nargin > 1, setStatus(msg); end
        else
            set(busyButtons, 'Enable', 'on');
            fig.Pointer = 'arrow';
            updateActionEnable();
        end
        drawnow;
    end

    function showProgress(ttl, msg)
        if ~isempty(curDlg) && isvalid(curDlg)
            curDlg.Title = ttl; curDlg.Message = msg;
        else
            curDlg = uiprogressdlg(fig, 'Title', ttl, 'Message', msg, ...
                'Indeterminate', 'on');
        end
        drawnow;
    end

    function closeProgress()
        if ~isempty(curDlg) && isvalid(curDlg), close(curDlg); end
        curDlg = [];
    end

    function finishBusy()
        if isvalid(fig)
            closeProgress();
            setBusy(false);
        end
    end

    function setStatus(msg)
        lblStatus.Text = msg;
        drawnow limitrate;
    end

    function appendLog(lines)
        if ischar(lines) || isstring(lines), lines = splitlines(string(lines)); end
        lines = cellstr(lines(:));
        v = txtLog.Value;
        if isscalar(v) && isempty(v{1}), v = {}; end
        v = [v(:); lines];
        if numel(v) > 5000, v = v(end-4999:end); end
        txtLog.Value = v;
        try scroll(txtLog, 'bottom'); catch, end
    end

    function showError(ttl, ME)
        closeProgress();
        appendLog(sprintf('ERROR (%s): %s', ttl, ME.message));
        setStatus(['Error: ' ME.message]);
        uialert(fig, ME.message, ttl);
    end

    function d = defaultMatDir()
        d = fullfile(fileparts(scriptDir), 'mats_files');
    end

    function checkDependencies()
        req = {'cw', 'frontend_dsp', 'processing_vital_signs', 'replotear'};
        miss = req(~cellfun(@(n) exist(n, 'file') == 2, req));
        if ~isempty(miss)
            appendLog(['NOTICE: The following are not in the path: ' strjoin(miss, ', ')]);
            setStatus(['Faltan archivos: ' strjoin(miss, ', ')]);
        end
        if ~isfolder(figDir)
            appendLog(['NOTICE: The figures folder was not found: ' figDir]);
        end
        if ~isfolder(syntheticDir)
            appendLog(['NOTICE: The synthetic signal folder was not found: ' syntheticDir]);
        end
        if ~license('test', 'Signal_Toolbox')
            appendLog('NOTICE: Signal Processing Toolbox not available (designfilt).');
        end
    end
end

% ========================================================================
% AUXILIAR FUNCTIONS
% ========================================================================
function runScriptIsolated(scriptPath)
% Runs a script (e.g., plot_figura6.m) in its own workspace.
% It must be a local, NON-nested function: scripts cannot create
% variables inside nested functions.
if ~isfile(scriptPath)
    error('The script was not found: %s', scriptPath);
end
run(scriptPath);
end

function fc = findFileColumn(H, C)
fc = [];
names = ["archivo", "file", "filename", "fichero", "captura", "grabacion", ...
    "grabación", "recording", "mat", "mat_file", "nombre"];
hl = lower(H);
for n = names
    fc = find(hl == n, 1);
    if ~isempty(fc), return; end
end
for c = 1:size(C, 2)
    col = C(:, c);
    isMat = cellfun(@(v) (ischar(v) || isstring(v)) && endsWith(lower(string(v)), ".mat"), col);
    if any(isMat), fc = c; return; end
end
end

function t = cellText(v)
if ischar(v) || isstring(v)
    t = strtrim(char(v));
else
    t = '';
end
end

function x = cellNum(v)
x = NaN;
if isempty(v), return; end
if (isnumeric(v) || islogical(v)) && isscalar(v)
    x = double(v);
elseif ischar(v) || isstring(v)
    x = str2double(strtrim(string(v)));
end
end

function S = resetState(S)
S.iq = []; S.Fs = NaN; S.rpm = NaN; S.bpm = NaN;
S.info = []; S.front_info = [];
end

function [v, st, c] = vitalStatus(val, info, pfx, unit)
fb   = getf(info, [pfx '_fallback'], false);
low  = getf(info, [pfx '_low_confidence'], false);
cand = getf(info, [pfx '_candidate_' unit], NaN);
if fb || ~isfinite(val)
    v = 'NOT DETECTED';
    if isfinite(cand)
        st = sprintf('candidate %.1f %s rejected', cand, unit);
    else
        st = 'without detection';
    end
    c = [0.80 0.25 0.25];
elseif low
    v = sprintf('%.1f %s', val, unit);
    st = 'LOW CONFIDENCE';
    c = [0.90 0.55 0.10];
else
    v = sprintf('%.1f %s', val, unit);
    st = 'OK';
    c = [0.20 0.60 0.30];
end
end

function v = getf(s, name, def)
if isstruct(s) && isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
else
    v = def;
end
end

function s = num(v, fmt)
if isempty(v) || ~isnumeric(v) && ~islogical(v) || ~isfinite(double(v(1)))
    s = '--';
else
    s = sprintf(fmt, double(v(1)));
end
end

function s = onoff(tf)
if tf, s = 'on'; else, s = 'off'; end
end

% ------------------------------------------------------------------------
% PLOTDASHBOARD (9 FIGURES)
% ------------------------------------------------------------------------
function plotDashboard(ax, rx_raw, cfg, iq_bb, Fs_bb, rpm, bpm, info)
for k = 1:9
    cla(ax(k), 'reset');
    hold(ax(k), 'on'); grid(ax(k), 'on'); box(ax(k), 'on');
end
if isempty(info), return; end

rr_txt = 'NO DET.'; if isfinite(rpm), rr_txt = sprintf('%.1f rpm', rpm); end
hr_txt = 'NO DET.'; if isfinite(bpm), hr_txt = sprintf('%.1f bpm', bpm); end

% 1) RX Level per Block
a = ax(1);
if ~isempty(cfg) && all(isfield(cfg, {'block_peak', 'block_rms', 'actual_counts', 'block_len'}))
    n_blk = numel(cfg.block_peak);
    t_blk = (0:n_blk-1)*(cfg.block_len/cfg.fs);
    plot(a, t_blk, cfg.block_peak, 'b');
    plot(a, t_blk, cfg.block_rms, 'c');
    yline(a, 0.99, ':r');
    idx_inc = cfg.actual_counts ~= cfg.block_len;
    if any(idx_inc)
        plot(a, t_blk(idx_inc), cfg.block_peak(idx_inc), 'rx');
    end
    xlabel(a, 's'); ylabel(a, 'amplitude');
    title(a, sprintf('RX (%d incomplete blocks)', nnz(idx_inc)));
elseif ~isempty(rx_raw) && ~isempty(cfg)
    n_raw = min(numel(rx_raw), round(0.01*cfg.fs));
    t_ms = (0:n_raw-1)/cfg.fs*1e3;
    plot(a, t_ms, real(rx_raw(1:n_raw)));
    plot(a, t_ms, imag(rx_raw(1:n_raw)));
    xlabel(a, 'ms'); ylabel(a, 'amplitude'); title(a, 'Raw RX');
else
    noData(a, 'RX');
end

% 2) Uncentered baseband IQ
a = ax(2);
if ~isempty(iq_bb)
    iq_bb = iq_bb(:);
    idx_c = round(linspace(1, numel(iq_bb), min(8000, numel(iq_bb))));
    plot(a, real(iq_bb(idx_c)), imag(iq_bb(idx_c)), '.', 'MarkerSize', 3);
    plot(a, 0, 0, 'r+', 'MarkerSize', 10, 'LineWidth', 1.5);
    axis(a, 'equal');
    xlabel(a, 'I'); ylabel(a, 'Q');
    title(a, sprintf('Base-band IQ @ %.0f Hz', Fs_bb));
else
    noData(a, 'Base-band IQ');
end

% 3) Raw Low-IF FFT
a = ax(3);
if ~isempty(rx_raw) && ~isempty(cfg)
    plotFftComplex(a, rx_raw, cfg.fs, 262144, [-150 150], 1e3);
    xline(a, cfg.tx_tone_hz/1e3, '--r', sprintf('%.0f kHz', cfg.tx_tone_hz/1e3));
    xlabel(a, 'kHz'); ylabel(a, 'dB'); title(a, 'Raw FFT RX');
else
    noData(a, 'Raw FFT RX');
end

% 4) Phase
a = ax(4);
t = (0:numel(info.phi)-1).'/info.Fs;
plot(a, t, info.phi, 'LineWidth', 0.8);
xlabel(a, 's'); ylabel(a, 'rad'); title(a, 'Unwrapped phase');

% 5) Respiration
a = ax(5);
t = (0:numel(info.x_rr)-1).'/info.Fs;
plot(a, t, info.x_rr, 'LineWidth', 1.0);
xlabel(a, 's'); ylabel(a, 'rad'); title(a, ['Respiration: ' rr_txt]);

% 6) Cardiac
a = ax(6);
t = (0:numel(info.x_hr)-1).'/info.Fs;
plot(a, t, info.x_hr, 'LineWidth', 0.8);
xlabel(a, 's'); ylabel(a, 'rad'); title(a, ['Cardiac: ' hr_txt]);

% 7) RR spectrum
a = ax(7);
if ~isempty(info.P_rr)
    plot(a, info.f_rr_axis, 20*log10(info.P_rr+1e-12), 'LineWidth', 1.1);
end
if isfinite(info.f_rr_est)
    xline(a, info.f_rr_est, '--r', rr_txt);
end
xlim(a, [0 1.2]); xlabel(a, 'Hz'); ylabel(a, 'dB'); title(a, 'Respiratory spectrum');

% 8) HR spectrum
a = ax(8);
if ~isempty(info.P_hr)
    plot(a, info.f_hr_axis, 20*log10(info.P_hr+1e-12), 'LineWidth', 1.1);
end
if isfinite(info.f_hr_est)
    xline(a, info.f_hr_est, '--r', hr_txt);
end
if isfinite(info.f_rr_est)
    for h = 2:6
        fh = h*info.f_rr_est;
        if fh >= 0.4 && fh <= 3.6
            xline(a, fh, ':', sprintf('%dxRR', h), 'Color', [0.6 0.6 0.6]);
        end
    end
end
xlim(a, [0.4 3.6]); xlabel(a, 'Hz'); ylabel(a, 'dB'); title(a, 'Cardiac spectrum');

% 9) HR per windows
a = ax(9);
if ~isempty(info.hr_window_bpm)
    stem(a, 1:numel(info.hr_window_bpm), info.hr_window_bpm, 'filled');
    if isfinite(bpm), yline(a, bpm, '--r'); end
    xlabel(a, 'window'); ylabel(a, 'bpm');
    if isfinite(info.hr_agreement)
        title(a, sprintf('HR per window (agreement %.0f%%)', 100*info.hr_agreement));
    else
        title(a, 'HR per window');
    end
else
    noData(a, 'HR per window');
end
end

function noData(a, ttl)
xlim(a, [0 1]); ylim(a, [0 1]);
text(a, 0.5, 0.5, 'Sin datos', 'HorizontalAlignment', 'center');
title(a, ttl);
axis(a, 'off');
end

function plotFftComplex(a, x, Fs, nfft_max, xlim_values, unit_scale)
x = x(:);
N = min(numel(x), nfft_max);
Nfft = 2^nextpow2(N);
w = hamming(N);
X = fftshift(fft(x(1:N).*w, Nfft));
f = (-Nfft/2:Nfft/2-1)*Fs/Nfft;
plot(a, f/unit_scale, 20*log10(abs(X)+1e-12), 'LineWidth', 1.0);
xlim(a, xlim_values);
end
