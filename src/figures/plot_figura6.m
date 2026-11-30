%% =========================================================
% FIGURE 6 - EXPERIMENTAL PERFORMANCE AND ABLATION ANALYSIS
% ECHO - SoftwareX
%
% Data source:
% benchmarks/resultados_ablacion_ECHO*.xlsx
% Workbook sheets: Resultados and Resumen
%
% RR: 60 accepted estimates
% HR: 63 accepted estimates
%
% Ablation metrics: independent samples per configuration
%% =========================================================

close all;
clc;

%% 1. PROJECT PATHS

analysis_dir = fileparts(mfilename('fullpath'));  % ECHO/src/figures
src_dir = fileparts(analysis_dir);                % ECHO/src
project_dir = fileparts(src_dir);                 % ECHO

addpath(project_dir);
setupProject();

output_dir = fullfile(analysis_dir, 'paper_figures');

if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end

%% 2. LOCATE EXCEL WORKBOOK

xlsx_files = dir(fullfile(project_dir, ...
    'benchmarks', 'resultados_ablacion_ECHO*.xlsx'));

if isempty(xlsx_files)
    error('ECHO ablation workbook not found in benchmarks folder.');
end

[~, idx_latest] = max([xlsx_files.datenum]);

excel_file = fullfile( ...
    xlsx_files(idx_latest).folder, ...
    xlsx_files(idx_latest).name);

fprintf('\nWorkbook selected: %s\n', excel_file);

%% 3. READ WORKBOOK SHEETS

detail_sheet = 'Resultados';
metrics_sheet = 'Resumen';

detail = readcell(excel_file, 'Sheet', detail_sheet);
metrics = readcell(excel_file, 'Sheet', metrics_sheet);

% The new workbook stores all configurations in one long-format sheet.
% For the scatter plots, retain Original_control (one row per capture).
% The Resumen sheet contains the independent metrics for each variant.

detail_variants = strtrim(string( ...
    detail(2:end, findColumnIndex(detail, 'Variante'))));

original_rows = find(detail_variants == "Original_control") + 1;

if isempty(original_rows)
    error('No rows with Variante = Original_control were found in Resultados.');
end

detail_original = [detail(1,:); detail(original_rows,:)];

% Number of unique capture rows in the Original_control configuration.
n_total = size(detail_original, 1) - 1;

%% 4. EXTRACT ORIGINAL RR AND HR ESTIMATES

% New workbook column mapping:
% HR_real -> reference HR
% RR_real -> reference RR
% HR_bpm  -> estimated HR
% RR_rpm  -> estimated RR

HR_reference = readNumericColumn(detail_original, 'HR_real');
RR_reference = readNumericColumn(detail_original, 'RR_real');

HR_estimated = readNumericColumn(detail_original, 'HR_bpm');
RR_estimated = readNumericColumn(detail_original, 'RR_rpm');

% Valid estimates with available reference values.

valid_HR = isfinite(HR_reference) & isfinite(HR_estimated);
valid_RR = isfinite(RR_reference) & isfinite(RR_estimated);

HR_ref = HR_reference(valid_HR);
HR_est = HR_estimated(valid_HR);

RR_ref = RR_reference(valid_RR);
RR_est = RR_estimated(valid_RR);

n_HR = numel(HR_est);
n_RR = numel(RR_est);

% Calculate original pipeline errors.

HR_error = HR_est - HR_ref;
RR_error = RR_est - RR_ref;

HR_MAE_data = mean(abs(HR_error));
HR_RMSE_data = sqrt(mean(HR_error.^2));

RR_MAE_data = mean(abs(RR_error));
RR_RMSE_data = sqrt(mean(RR_error.^2));

fprintf('\nORIGINAL PIPELINE\n');
fprintf('RR: %d/%d | MAE: %.3f | RMSE: %.3f\n', ...
    n_RR, n_total, RR_MAE_data, RR_RMSE_data);

fprintf('HR: %d/%d | MAE: %.3f | RMSE: %.3f\n', ...
    n_HR, n_total, HR_MAE_data, HR_RMSE_data);

%% 5. EXTRACT INDEPENDENT ABLATION METRICS

% Base_ablacion is omitted because the workbook reports it as a duplicate
% of Original_control.

variant_keys = [
    "Original_control"
    "Sin_correccion_portadora"
    "Centro_IQ_estatico_Kasa"
    "Sin_detrend_cubico"
];

variant_labels = [
    "Original"
    "No carrier correction"
    "Static Kasa centering"
    "No cubic detrending"
];

metric_variants = strtrim(string( ...
    metrics(2:end, findColumnIndex(metrics, 'VarianteResumen'))));

n_variants = numel(variant_keys);

HR_MAE = nan(n_variants, 1);
HR_RMSE = nan(n_variants, 1);
HR_accepted = nan(n_variants, 1);
HR_coverage = nan(n_variants, 1);

RR_MAE = nan(n_variants, 1);
RR_RMSE = nan(n_variants, 1);
RR_accepted = nan(n_variants, 1);
RR_coverage = nan(n_variants, 1);

% Read summary columns using the new workbook headers.

M_HR_MAE = readNumericColumn(metrics, 'HR_MAE_bpm');
M_HR_RMSE = readNumericColumn(metrics, 'HR_RMSE_bpm');
M_HR_accepted = readNumericColumn(metrics, 'HR_aceptadas');
M_HR_coverage = readNumericColumn(metrics, 'HR_cobertura_ref_pct');

M_RR_MAE = readNumericColumn(metrics, 'RR_MAE_rpm');
M_RR_RMSE = readNumericColumn(metrics, 'RR_RMSE_rpm');
M_RR_accepted = readNumericColumn(metrics, 'RR_aceptadas');
M_RR_coverage = readNumericColumn(metrics, 'RR_cobertura_ref_pct');

for k = 1:n_variants

    row = find(metric_variants == variant_keys(k), 1);

    if isempty(row)
        error('Missing ablation configuration: %s', variant_keys(k));
    end

    HR_MAE(k) = M_HR_MAE(row);
    HR_RMSE(k) = M_HR_RMSE(row);
    HR_accepted(k) = M_HR_accepted(row);
    HR_coverage(k) = M_HR_coverage(row);

    RR_MAE(k) = M_RR_MAE(row);
    RR_RMSE(k) = M_RR_RMSE(row);
    RR_accepted(k) = M_RR_accepted(row);
    RR_coverage(k) = M_RR_coverage(row);

end

%% 6. VERIFY ORIGINAL RESULTS

if n_HR ~= HR_accepted(1)
    warning('HR accepted count differs between Resultados and Resumen sheets.');
end

if n_RR ~= RR_accepted(1)
    warning('RR accepted count differs between Resultados and Resumen sheets.');
end

fprintf('\nINDEPENDENT ABLATION RESULTS\n');

for k = 1:n_variants

    fprintf('\n%s\n', variant_labels(k));

    fprintf('RR: %d/%d | Coverage: %.2f%% | MAE: %.3f | RMSE: %.3f\n', ...
        RR_accepted(k), n_total, RR_coverage(k), ...
        RR_MAE(k), RR_RMSE(k));

    fprintf('HR: %d/%d | Coverage: %.2f%% | MAE: %.3f | RMSE: %.3f\n', ...
        HR_accepted(k), n_total, HR_coverage(k), ...
        HR_MAE(k), HR_RMSE(k));

end

%% 7. CREATE FIGURE

fig = figure( ...
    'Color', 'w', ...
    'Units', 'centimeters', ...
    'Position', [2 2 25 18]);

tl = tiledlayout(fig, 2, 2, ...
    'TileSpacing', 'compact', ...
    'Padding', 'compact');

%% (a) RESPIRATORY RATE: ESTIMATED VS REFERENCE

ax1 = nexttile(tl);

makeScatterPanel(ax1, RR_ref, RR_est, ...
    '(a) Respiratory rate estimation', ...
    'Reference RR (breaths/min)', ...
    'Estimated RR (breaths/min)', ...
    n_total);

%% (b) HEART RATE: ESTIMATED VS REFERENCE

ax2 = nexttile(tl);

makeScatterPanel(ax2, HR_ref, HR_est, ...
    '(b) Heart rate estimation', ...
    'Reference HR (bpm)', ...
    'Estimated HR (bpm)', ...
    n_total);

%% (c) RESPIRATORY RATE ABLATION

ax3 = nexttile(tl);

makeAblationPanel(ax3, ...
    RR_MAE, RR_RMSE, ...
    RR_accepted, RR_coverage, ...
    variant_labels, n_total, ...
    'Respiratory rate ablation', ...
    'Error (breaths/min)');

%% (d) HEART RATE ABLATION

ax4 = nexttile(tl);

makeAblationPanel(ax4, ...
    HR_MAE, HR_RMSE, ...
    HR_accepted, HR_coverage, ...
    variant_labels, n_total, ...
    'Heart rate ablation', ...
    'Error (bpm)');

%% 8. GLOBAL FORMATTING

set([ax1 ax2 ax3 ax4], ...
    'FontName', 'Arial', ...
    'FontSize', 8, ...
    'LineWidth', 0.8);

sgtitle(tl, ...
    'ECHO experimental performance and independent ablation analysis', ...
    'FontSize', 11, ...
    'FontWeight', 'bold');

%% 9. EXPORT FIGURE

exportgraphics(fig, ...
    fullfile(output_dir, 'Figure6_performance_ablation.pdf'), ...
    'ContentType', 'vector');

exportgraphics(fig, ...
    fullfile(output_dir, 'Figure6_performance_ablation.png'), ...
    'Resolution', 600);

savefig(fig, ...
    fullfile(output_dir, 'Figure6_performance_ablation.fig'));

fprintf('\n============================================\n');
fprintf('FIGURE 6 GENERATED SUCCESSFULLY\n');
fprintf('Output directory: %s\n', output_dir);
fprintf('============================================\n');


%% =========================================================
% LOCAL FUNCTIONS
%% =========================================================

function idx = findColumnIndex(C, column_name)

headers = strtrim(string(C(1,:)));

idx = find(headers == string(column_name), 1);

if isempty(idx)
    error('Column not found: %s', column_name);
end

end


function values = readNumericColumn(C, column_name)

idx = findColumnIndex(C, column_name);

raw = C(2:end, idx);

values = nan(numel(raw), 1);

for i = 1:numel(raw)

    v = raw{i};

    if isempty(v)
        continue;

    elseif isnumeric(v) && isscalar(v)

        values(i) = double(v);

    elseif islogical(v) && isscalar(v)

        values(i) = double(v);

    elseif ischar(v) || isstring(v)

        s = strtrim(string(v));

        if strlength(s) > 0
            values(i) = str2double(s);
        end

    end

end

end


function makeScatterPanel(ax, reference, estimated, ...
    panel_title, x_label, y_label, n_total)

scatter(ax, reference, estimated, ...
    32, 'filled', ...
    'MarkerFaceColor', [0.18 0.48 0.68], ...
    'MarkerFaceAlpha', 0.80);

hold(ax, 'on');
grid(ax, 'on');
box(ax, 'on');

% Identity line

all_values = [reference(:); estimated(:)];

lo = floor((min(all_values)-2)/5)*5;
hi = ceil((max(all_values)+2)/5)*5;

plot(ax, [lo hi], [lo hi], 'k--', ...
    'LineWidth', 1.1, ...
    'DisplayName', 'Identity line');

xlim(ax, [lo hi]);
ylim(ax, [lo hi]);

axis(ax, 'square');

% Error statistics

err = estimated - reference;

mae = mean(abs(err));
rmse = sqrt(mean(err.^2));

annotation_text = sprintf( ...
    'Accepted: %d/%d\nMAE: %.3f\nRMSE: %.3f', ...
    numel(estimated), n_total, mae, rmse);

text(ax, 0.04, 0.96, annotation_text, ...
    'Units', 'normalized', ...
    'VerticalAlignment', 'top', ...
    'FontSize', 8, ...
    'BackgroundColor', 'w', ...
    'EdgeColor', [0.8 0.8 0.8], ...
    'Margin', 4);

xlabel(ax, x_label);
ylabel(ax, y_label);

title(ax, panel_title, 'FontWeight', 'bold');

end


function makeAblationPanel(ax, mae, rmse, ...
    n_accepted, coverage, variant_labels, n_total, ...
    panel_title, x_label)

Y = [mae(:), rmse(:)];

b = barh(ax, Y, 'grouped');

b(1).FaceColor = [0.20 0.48 0.68];
b(2).FaceColor = [0.86 0.55 0.25];

hold(ax, 'on');
grid(ax, 'on');
box(ax, 'on');

% Independent coverage labels

labels = strings(numel(variant_labels), 1);

for k = 1:numel(variant_labels)

    labels(k) = sprintf('%s (%d/%d; %.1f%%)', ...
        variant_labels(k), ...
        n_accepted(k), n_total, coverage(k));

end

yticks(ax, 1:numel(variant_labels));
yticklabels(ax, labels);

set(ax, 'YDir', 'reverse');

% Manually position numerical labels
% Blue bar: upper position
% Orange bar: lower position

max_value = max(Y(:));
dx = 0.025 * max_value;

offset = 0.18;

for k = 1:numel(variant_labels)

    text(ax, mae(k)+dx, k-offset, ...
        sprintf('%.2f', mae(k)), ...
        'FontSize', 8, ...
        'VerticalAlignment', 'middle', ...
        'Clipping', 'on');

    text(ax, rmse(k)+dx, k+offset, ...
        sprintf('%.2f', rmse(k)), ...
        'FontSize', 8, ...
        'VerticalAlignment', 'middle', ...
        'Clipping', 'on');

end

xlim(ax, [0 max_value*1.22]);

xlabel(ax, x_label);

title(ax, panel_title, 'FontWeight', 'bold');

legend(ax, {'MAE', 'RMSE'}, ...
    'Location', 'best', ...
    'FontSize', 7);

end
