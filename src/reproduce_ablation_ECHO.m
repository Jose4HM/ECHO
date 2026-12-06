function outputs = reproduce_ablation_ECHO(makeFigures)
%REPRODUCE_ABLATION_ECHO Run the ECHO ablation and rejection analyses.
%
% Executes:
%   1. m1_evaluate_ablation_ECHO.m
%   2. m2_ablation_metrics_ECHO.m
%   3. m3_rejection_analysis_ECHO.m
%
% Input:
%   benchmarks/ECHO_samples.xlsx
%   data/S<participant>_<sample>.mat, one file per ID in the Samples sheet.
%   The recording count is inferred from the matched files and references.
%
% Outputs:
%   benchmarks/M1_results_ablation_ECHO.xlsx
%   benchmarks/M2_ECHO_ablation_detailed_captures.xlsx
%   benchmarks/M3_rejection_analysis_ECHO.xlsx and benchmarks/figures/
%
%   outputs = reproduce_ablation_ECHO(false) generates the workbooks only.

if nargin == 0
    makeFigures = true;
end
validateattributes(makeFigures, {'logical'}, {'scalar'}, mfilename, 'makeFigures');

clc;

%% 1. Locate project folders

src_dir = fileparts(mfilename('fullpath'));
project_dir = fileparts(src_dir);

benchmarks_dir = fullfile(project_dir, 'benchmarks');
data_dir = fullfile(project_dir, 'data');

m1_file = fullfile(benchmarks_dir, ...
    'm1_evaluate_ablation_ECHO.m');

m2_file = fullfile(benchmarks_dir, ...
    'm2_ablation_metrics_ECHO.m');

m3_file = fullfile(benchmarks_dir, ...
    'm3_rejection_analysis_ECHO.m');

references_file = fullfile(benchmarks_dir, ...
    'ECHO_samples.xlsx');

results_file = fullfile(benchmarks_dir, ...
    'M1_results_ablation_ECHO.xlsx');

detailed_file = fullfile(benchmarks_dir, ...
    'M2_ECHO_ablation_detailed_captures.xlsx');

problems = {};

%% 2. Check required folders and files

required_files = { ...
    m1_file, ...
    m2_file, ...
    m3_file, ...
    references_file};

for k = 1:numel(required_files)
    if ~isfile(required_files{k})
        problems{end+1} = ...
            ['Missing file: ' required_files{k}];
    end
end

if ~isfolder(data_dir)
    problems{end+1} = ...
        ['Missing data folder: ' data_dir];
end

%% 3. Check MATLAB dependencies

addpath(src_dir, '-begin');
if isfolder(benchmarks_dir)
    addpath(benchmarks_dir, '-begin');
end
required_functions = { ...
    'frontend_dsp', ...
    'processing_vital_signs', ...
    'designfilt', ...
    'readcell', ...
    'writetable'};

for k = 1:numel(required_functions)

    if isempty(which(required_functions{k}))

        problems{end+1} = sprintf( ...
            'MATLAB dependency not found: %s', ...
            required_functions{k});

    end
end

%% 4. Discover and validate the recordings in data/

recording_ids = strings(0,1);
recording_files = {};


if isfolder(data_dir)

    files = dir(fullfile(data_dir, 'S*.mat'));

    for k = 1:numel(files)

        tok = regexp(files(k).name, ...
            '^S(\d+)_(\d+)\.mat$', ...
            'tokens', 'once');

        if isempty(tok)
            continue;
        end

        subject = str2double(tok{1});
        sample = str2double(tok{2});

        if subject < 1 || sample < 1
            continue;
        end

        expected_name = sprintf( ...
            'S%d_%d.mat', subject, sample);

        if ~strcmp(files(k).name, expected_name)

            problems{end+1} = sprintf( ...
                'Non-canonical recording name: %s', ...
                files(k).name);

        end

        recording_ids(end+1,1) = ...
            sprintf('%d_%d', subject, sample);

        recording_files{end+1,1} = ...
            fullfile(data_dir, files(k).name);

        %% Check MAT contents

        mat_file = recording_files{end};

        try

            variables = whos('-file', mat_file);
            variable_names = {variables.name};

            if ismember('rx_continuous', variable_names)
                rx_name = 'rx_continuous';

            elseif ismember('rx', variable_names)
                rx_name = 'rx';

            else
                rx_name = '';

                problems{end+1} = sprintf( ...
                    '%s: missing rx or rx_continuous.', ...
                    files(k).name);
            end

            if ~ismember('cfg', variable_names)

                problems{end+1} = sprintf( ...
                    '%s: missing cfg structure.', ...
                    files(k).name);

            end

            if ~isempty(rx_name)

                idx = find(strcmp(variable_names, ...
                    rx_name), 1);

                numeric_classes = { ...
                    'double','single', ...
                    'int8','uint8', ...
                    'int16','uint16', ...
                    'int32','uint32', ...
                    'int64','uint64'};

                if ~ismember(variables(idx).class, ...
                        numeric_classes)

                    problems{end+1} = sprintf( ...
                        '%s: I/Q signal must be numeric.', ...
                        files(k).name);

                end

            end

            if ismember('cfg', variable_names)

                S = load(mat_file, 'cfg');
                cfg = S.cfg;

                if ~isstruct(cfg)

                    problems{end+1} = sprintf( ...
                        '%s: cfg must be a structure.', ...
                        files(k).name);

                else

                    if ~isfield(cfg,'fs') || ...
                            ~isnumeric(cfg.fs) || ...
                            ~isscalar(cfg.fs) || ...
                            ~isfinite(cfg.fs) || cfg.fs <= 0

                        problems{end+1} = sprintf( ...
                            '%s: invalid cfg.fs.', ...
                            files(k).name);

                    end

                    if ~isfield(cfg,'tx_tone_hz') || ...
                            ~isnumeric(cfg.tx_tone_hz) || ...
                            ~isscalar(cfg.tx_tone_hz) || ...
                            ~isfinite(cfg.tx_tone_hz)

                        problems{end+1} = sprintf( ...
                            '%s: invalid cfg.tx_tone_hz.', ...
                            files(k).name);

                    end

                end

            end

        catch ME

            problems{end+1} = sprintf( ...
                '%s: %s', files(k).name, ME.message);

        end

    end

    %% Check recording availability

    if isempty(recording_files)

        problems{end+1} = ...
            'No valid MATLAB recordings found in data folder.';

    end

    %% Check duplicate identifiers

    if numel(unique(recording_ids)) ~= ...
            numel(recording_ids)

        problems{end+1} = ...
            'Duplicate recording identifiers found.';

    end

end


%% 5. Validate reference Excel

if isfile(references_file)

    try

        C = readcell(references_file, 'Sheet', 'Samples');

        if size(C,2) < 3 || isempty(C)

            problems{end+1} = ...
                'ECHO_samples.xlsx must contain at least 3 columns.';

        elseif ~isequal(string(C(1,1:3)),["ID","REAL RR","REAL HR"])

            problems{end+1} = ...
                'The first three Samples headers must be ID, REAL RR and REAL HR.';

        else

            reference_ids = strings(0,1);

            for k = 2:size(C,1)

                if isempty(C{k,1})
                    continue;
                end

                id = strtrim(string(C{k,1}));

                if ismissing(id) || strlength(id) == 0
                    continue;
                end

                tok = regexp(char(id), ...
                    '^(\d+)_(\d+)$', ...
                    'tokens', 'once');

                if isempty(tok)

                    problems{end+1} = sprintf( ...
                        'Invalid reference ID in row %d: %s', ...
                        k, char(id));

                    continue;

                end

                rr = local_number(C{k,2});
                hr = local_number(C{k,3});

                if ~isfinite(rr) || ~isfinite(hr)

                    problems{end+1} = sprintf( ...
                        'Invalid RR/HR reference in row %d.', k);

                end

                participant = str2double(tok{1});
                sample = str2double(tok{2});
                canonical = sprintf('%d_%d',participant,sample);
                if participant < 1 || sample < 1 || id ~= string(canonical)
                    problems{end+1} = sprintf( ...
                        'Use a canonical participant_sample ID in row %d: %s',k,char(id));
                    continue;
                end
                reference_ids(end+1,1) = string(canonical);

            end

            if isempty(reference_ids)

                problems{end+1} = sprintf( ...
                    'No reference IDs found.');

            end

            if numel(unique(reference_ids)) ~= ...
                    numel(reference_ids)

                problems{end+1} = ...
                    'Duplicate IDs in ECHO_samples.xlsx.';

            end

            missing_ids = setdiff( ...
                recording_ids, reference_ids);

            extra_ids = setdiff( ...
                reference_ids, recording_ids);

            if ~isempty(missing_ids)

                problems{end+1} = ...
                    ['Missing references: ' ...
                    strjoin(cellstr(missing_ids), ', ')];

            end

            if ~isempty(extra_ids)

                problems{end+1} = ...
                    ['References without recordings: ' ...
                    strjoin(cellstr(extra_ids), ', ')];

            end

        end

    catch ME

        problems{end+1} = ...
            ['Cannot read ECHO_samples.xlsx: ' ME.message];

    end

end

%% 6. Stop if any requirement is missing

if ~isempty(problems)

    fprintf('\n========================================\n');
    fprintf(' ECHO REPRODUCTION - PRECHECK FAILED\n');
    fprintf('========================================\n\n');

    for k = 1:numel(problems)
        fprintf('[%d] %s\n', k, problems{k});
    end

    fprintf('\nNo analysis was executed.\n');

    error('ECHO:PrecheckFailed', ...
        'Please correct the missing requirements.');

end

fprintf('\n========================================\n');
fprintf(' ECHO REPRODUCTION - PRECHECK PASSED\n');
fprintf('========================================\n');

fprintf('%d recordings and references verified.\n',numel(recording_ids));
fprintf('MATLAB dependencies available.\n\n');

%% 7. Execute analyses from benchmarks

original_dir = pwd;
restore_dir = onCleanup(@() cd(original_dir));

cd(benchmarks_dir);

fprintf('Existing output files, if any, will be overwritten.\n');

%% 8. M1 - Ablation evaluation

fprintf('\n========================================\n');
fprintf(' M1 - ABLATION EVALUATION\n');
fprintf('========================================\n');

run_script_isolated(m1_file);

if ~isfile(results_file)

    error('ECHO:M1Failed', ...
        'M1 did not generate M1_results_ablation_ECHO.xlsx.');

end

%% 9. Validate M1 output

try

    R = readtable(results_file, ...
        'Sheet', 'Resultados');

    Summary = readtable(results_file, ...
        'Sheet', 'Resumen');

catch ME

    error('ECHO:M1InvalidOutput', ...
        'Invalid M1 output: %s', ME.message);

end

expectedVariants = ["Base_ECHO"; "Sin_correccion_portadora"; "Centro_IQ_estatico_Kasa"];
expectedRows = numel(recording_ids)*numel(expectedVariants);
if height(R) ~= expectedRows

    error('ECHO:M1Incomplete', ...
        'Expected %d result rows; found %d.', expectedRows,height(R));

end

if ~isequal(sort(string(Summary.VarianteResumen)),sort(expectedVariants))

    error('ECHO:M1Summary', ...
        'M1 summary does not contain the three expected configurations.');

end

required_results = ["Archivo","Variante","Estado","RR_real","HR_real", ...
    "rr_candidate_rpm","hr_candidate_bpm"];
if ~all(ismember(required_results,string(R.Properties.VariableNames)))

    error('ECHO:M1State', ...
        'M1 is missing columns required for downstream analysis.');

end

% Verify one result per matched recording and variant.
expected_keys = "S" + recording_ids + ".mat|" + expectedVariants.';
actual_keys = string(R.Archivo) + "|" + string(R.Variante);
if ~isequal(sort(actual_keys),sort(expected_keys(:)))
    error('ECHO:M1UnexpectedRecordings', ...
        'M1 results do not match the expected recording/variant pairs.');
end

states = string(R.Estado);

failed = states == "ERROR" | ...
         states == "ERROR_FRONTEND";

if any(failed)

    error('ECHO:M1ProcessingErrors', ...
        '%d processing errors detected. M2 and M3 were not executed.', ...
        nnz(failed));

end

fprintf('\nM1 completed successfully.\n');

%% 10. M2 - Metrics analysis

fprintf('\n========================================\n');
fprintf(' M2 - METRICS ANALYSIS\n');
fprintf('========================================\n');

m2_ablation_metrics_ECHO(results_file, references_file, detailed_file);

%% 11. Validate M2 output

if ~isfile(detailed_file)

    error('ECHO:M2Failed', ...
        'M2 did not generate M2_ECHO_ablation_detailed_captures.xlsx.');

end

D = readtable(detailed_file, 'Sheet', 'Detalle');

if height(D) ~= 2*expectedRows

    error('ECHO:M2Incomplete', ...
        'Expected %d detailed rows; found %d.', 2*expectedRows,height(D));

end

%% 12. M3 - Rejection analysis

fprintf('\n========================================\n');
fprintf(' M3 - REJECTION ANALYSIS\n');
fprintf('========================================\n');

rr_valid = isfinite(local_column(R.RR_real)) & isfinite(local_column(R.rr_candidate_rpm));
hr_valid = isfinite(local_column(R.HR_real)) & isfinite(local_column(R.hr_candidate_bpm));
if ~any(rr_valid | hr_valid)
    error('ECHO:M3NoEvaluableData', ...
        'M1 produced no RR or HR candidates with a valid reference for M3.');
end
rejection = m3_rejection_analysis_ECHO(results_file,references_file, ...
    benchmarks_dir,makeFigures);
if ~isfile(rejection.workbook)
    error('ECHO:M3Failed','M3 did not generate its result workbook.');
end

outputs = struct('M1',results_file,'M2',detailed_file,'M3',rejection.workbook);

%% 13. Final report

fprintf('\n========================================\n');
fprintf(' ECHO REPRODUCTION COMPLETED\n');
fprintf('========================================\n\n');

fprintf('Generated files:\n');
fprintf('1. %s\n', results_file);
fprintf('2. %s\n', detailed_file);
fprintf('3. %s\n', rejection.workbook);

fprintf('\nM1, M2 and M3 completed successfully.\n');

end


%% Helper: execute scripts in isolated workspace

function run_script_isolated(script_file)

    run(script_file);

end


%% Helper: convert Excel cell to numeric value

function x = local_number(v)

    if isnumeric(v) && isscalar(v)

        x = double(v);

    else

        x = str2double(strtrim(string(v)));

    end

end

function x = local_column(v)
    if isnumeric(v)
        x = double(v);
    else
        x = str2double(string(v));
    end
end
