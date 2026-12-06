function report = m4_benchmark_performance_ECHO(projectDir, outputFile, captureLimit)
% Measure offline ECHO performance with the same filters and switches as M1.
% From the ECHO root, run setupProject, then m4_benchmark_performance_ECHO.
% By default, the JSON is written to benchmarks/M4_performance_ECHO.json.
% Run in a fresh MATLAB process for an interpretable process peak on Windows.
% All S<subject>_<sample>.mat captures are measured by default.
% captureLimit optionally selects the first N captures for a smoke test.

if nargin < 1 || isempty(projectDir)
    projectDir = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || isempty(outputFile)
    outputFile = fullfile(projectDir, 'benchmarks', 'M4_performance_ECHO.json');
end
if nargin < 3 || isempty(captureLimit), captureLimit = Inf; end
validateattributes(captureLimit, {'numeric'}, {'scalar','positive'});
assert(isinf(captureLimit) || captureLimit == floor(captureLimit), ...
    'M4:InvalidLimit', 'captureLimit must be a positive integer or Inf.');

src = fullfile(projectDir, 'src');
assert(isfile(fullfile(src,'frontend_dsp.m')) && ...
    isfile(fullfile(src,'processing_vital_signs.m')), ...
    'M4:MissingSource', 'Expected ECHO source in %s.', src);
captures = dir(fullfile(projectDir,'data','S*.mat'));
validNames = matches(string({captures.name}), regexpPattern('^S\d+_\d+\.mat$'));
captures = captures(validNames);
assert(~isempty(captures), 'M4:MissingCaptures', 'No ECHO captures found.');
[~, order] = sort(string({captures.name}));
captures = captures(order(1:min(captureLimit,numel(order))));

previousPath = path;
restorePath = onCleanup(@() path(previousPath));
addpath(src, '-begin');
assert(strcmpi(which('frontend_dsp'), fullfile(src,'frontend_dsp.m')) && ...
    strcmpi(which('processing_vital_signs'), fullfile(src,'processing_vital_signs.m')), ...
    'M4:ShadowedSource', 'MATLAB resolved an ECHO function outside %s.', src);
process = processHandle();
memoryStart = processMemory(process);

fprintf('Warm-up: %s\n',captures(1).name);
warmup = measureCapture(captures(1), process);
assert(warmup.ok, 'M4:WarmupFailed', '%s', warmup.error);
memoryAfterWarmup = processMemory(process);
records = repmat(warmup,numel(captures),1);
for k = 1:numel(captures)
    records(k) = measureCapture(captures(k), process);
    fprintf('[%d/%d] %s | DSP %.3f s | total %.3f s\n', ...
        k,numel(captures),records(k).capture,records(k).processing_s, ...
        records(k).load_and_processing_s);
    if ~records(k).ok, fprintf('  %s\n', records(k).error); end
end
memoryEnd = processMemory(process);

ok = [records.ok];
assert(any(ok), 'M4:NoCompletedCaptures', 'No capture completed the measured pipeline.');
done = records(ok);
report.environment = environmentInfo(src);
report.protocol = struct('measurements_per_capture',1, ...
    'warmup_capture',warmup.capture, 'variant',"Base_ECHO", ...
    'processing_scope',"Frontend DSP, vital-sign filter design and RR/HR estimation", ...
    'total_scope',"MAT load and processing, offline without hardware or GUI", ...
    'memory_scope',"Windows process working set and lifetime peak, plus MATLAB array bytes", ...
    'size_scope',"Raw and decimated I/Q logical array bytes, with original MAT size reported separately");
report.n_attempted = numel(captures);
report.n_completed = nnz(ok);
report.timings_s = struct;
for f = ["load_s","frontend_s","filter_design_s","vital_signs_s", ...
        "processing_s","load_and_processing_s"]
    report.timings_s.(f) = describe([done.(f)]);
end
report.signal_duration_s = describe([done.duration_s]);
report.processing_to_recording_duration = describe([done.processing_s]./[done.duration_s]);
report.process_memory = struct('before_warmup',memoryStart, ...
    'after_warmup',memoryAfterWarmup,'after_measurements',memoryEnd);
report.data = struct('input_samples',sum([done.raw_samples]), ...
    'output_samples',sum([done.iq_samples]), ...
    'input_array_bytes',sum([done.raw_bytes]), 'output_array_bytes',sum([done.iq_bytes]), ...
    'source_mat_bytes',sum([done.mat_file_bytes]), ...
    'sample_reduction_factor',sum([done.raw_samples])/sum([done.iq_samples]), ...
    'byte_reduction_factor',sum([done.raw_bytes])/sum([done.iq_bytes]), ...
    'byte_reduction_pct',100*(1-sum([done.iq_bytes])/sum([done.raw_bytes])));
report.captures = records;
writelines(string(jsonencode(report,'PrettyPrint',true)),outputFile,Encoding='UTF-8');
fprintf('Saved %s (%d/%d captures)\n',outputFile,report.n_completed,report.n_attempted);
end

function rec = measureCapture(file, process)
rec = struct('capture',string(file.name),'ok',false,'error',"", ...
    'load_s',NaN,'frontend_s',NaN,'filter_design_s',NaN,'vital_signs_s',NaN, ...
    'processing_s',NaN,'load_and_processing_s',NaN,'duration_s',NaN, ...
    'raw_samples',NaN,'iq_samples',NaN,'raw_fs_hz',NaN,'iq_fs_hz',NaN, ...
    'raw_bytes',NaN,'iq_bytes',NaN,'mat_file_bytes',file.bytes, ...
    'rr_rpm',NaN,'hr_bpm',NaN,'process_peak_resident_bytes',NaN);
try
    totalTimer = tic;
    timer = tic;
    S = load(fullfile(file.folder, file.name));
    if isfield(S,'rx_continuous')
        raw = S.rx_continuous;
    else
        raw = S.rx;
    end
    cfg = S.cfg;
    cfg.debug_plots = false;
    clear S
    loadTime = toc(timer);
    rawInfo = whos('raw');
    rec.raw_samples = numel(raw);
    rec.raw_bytes = rawInfo.bytes;
    processingTimer = tic;
    timer = tic;
    evalc('[iq, fs] = frontend_dsp(raw, cfg);');
    frontTime = toc(timer);
    clear raw

    timer = tic;
    highpass = designfilt('highpassiir','FilterOrder',4, ...
        'HalfPowerFrequency',0.04,'SampleRate',fs);
    lowpass = designfilt('lowpassiir','FilterOrder',4, ...
        'HalfPowerFrequency',0.8,'SampleRate',fs);
    filterTime = toc(timer);
    opts = struct('use_carrier_correction',true,'use_dynamic_center',true);
    timer = tic;
    evalc('[rr, hr, info] = processing_vital_signs(iq, fs, highpass, lowpass, opts);');
    vitalTime = toc(timer);
    rec.processing_s = toc(processingTimer);
    rec.load_and_processing_s = toc(totalTimer);
    rec.load_s = loadTime;
    rec.frontend_s = frontTime;
    rec.filter_design_s = filterTime;
    rec.vital_signs_s = vitalTime;

    rec.iq_samples = numel(iq);
    rec.raw_fs_hz = cfg.fs;
    rec.iq_fs_hz = fs;
    rec.duration_s = rec.raw_samples/rec.raw_fs_hz;
    iqInfo = whos('iq');
    rec.iq_bytes = iqInfo.bytes;
    rec.rr_rpm = rr;
    rec.hr_bpm = hr;
    mem = processMemory(process);
    rec.process_peak_resident_bytes = mem.peak_resident_bytes;
    rec.ok = true;
catch errorInfo
    rec.error = string(errorInfo.message);
end
end

function info = environmentInfo(src)
info = struct('matlab_version',version,'matlab_release',version('-release'), ...
    'platform',computer,'signal_toolbox',ver('signal'), ...
    'processor',getenv('PROCESSOR_IDENTIFIER'), ...
    'logical_processors',str2double(getenv('NUMBER_OF_PROCESSORS')), ...
    'system_ram_bytes',NaN,'os_version',"",'source_dir',string(src));
if ispc
    [~,os] = system('ver');
    info.os_version = strtrim(string(os));
    try
        info.processor = winqueryreg('HKEY_LOCAL_MACHINE', ...
            'HARDWARE\DESCRIPTION\System\CentralProcessor\0','ProcessorNameString');
        [~,systemInfo] = memory;
        info.system_ram_bytes = systemInfo.PhysicalMemory.Total;
    catch
        % Environment metadata is optional.
    end
end
end

function p = processHandle()
p = [];
if ispc
    try
        p = System.Diagnostics.Process.GetCurrentProcess();
    catch
        warning('M4:ProcessMemoryUnavailable','Windows process memory is unavailable.');
    end
end
end

function m = processMemory(p)
m = struct('resident_bytes',NaN,'peak_resident_bytes',NaN,'private_bytes',NaN);
if ~isempty(p)
    p.Refresh();
    m.resident_bytes = double(p.WorkingSet64);
    m.peak_resident_bytes = double(p.PeakWorkingSet64);
    m.private_bytes = double(p.PrivateMemorySize64);
end
end

function stats = describe(x)
stats = struct('median',median(x),'p25',prctile(x,25),'p75',prctile(x,75), ...
    'p95',prctile(x,95),'min',min(x),'max',max(x));
end
