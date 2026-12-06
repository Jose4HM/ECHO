% =========================================================================
% ECHO - Conventional baseline for contactless RR and HR estimation
%
% Description:
%   Implements a conventional phase-demodulation method using atan2,
%   phase unwrapping, physiological filtering and FFT peak selection.
%
%   The same 70 recordings and common digital front-end are used
%   to compare this baseline against the complete ECHO pipeline.
%
%   Baseline exclusions:
%       - No residual carrier-offset compensation.
%       - No dynamic I/Q centering.
%       - No Kasa circle fitting.
%       - No cubic phase detrending.
%       - No confidence-based rejection.
% Necesitas: ECHO_samples.xlsx (con una hoja Samples) el mismo que se usa
% para las demás analiticas, en la carpeta root los 4 scripts con la
% carpeta mats_files que incluye los mats
% =========================================================================

clear; clc; close all;

%% 1. PROJECT PATHS

analysis_dir = fileparts(mfilename('fullpath'));
project_dir = fileparts(analysis_dir);

mat_dir = fullfile(project_dir,'data');

addpath(project_dir);
setupProject();

if ~isfolder(mat_dir)
    error('The m folder was not found: %s',mat_dir);
end

fprintf('\n============================================\n');
fprintf(' ECHO - CONVENTIONAL BASELINE COMPARISON\n');
fprintf('============================================\n');

%% 2. REFERENCE FILE
archivo_referencias = '';

candidatos_referencias = { ...
    fullfile('..', 'benchmarks', 'ECHO_samples.xlsx')};

for k = 1:numel(candidatos_referencias)

    ruta = fullfile(analysis_dir,candidatos_referencias{k});

    if isfile(ruta)
        archivo_referencias = ruta;
        break;
    end
end

if isempty(archivo_referencias)
    error('Reference Excel file not found: %s', ...
        fullfile(analysis_dir,'ablation','ECHO_samples.xlsx'));
end

hoja_referencias = 'Samples';


%% 3. FIND THE RECORDINGS
data = mat_dir;
lista = dir(fullfile(data, '**', 'S*.mat'));

archivos = {};
sujetos = [];
muestras = [];

for k = 1:numel(lista)

    tok = regexp(lista(k).name, ...
        '^S([1-8])_(\d+)\.mat$', ...
        'tokens','once');

    if isempty(tok)
        continue;
    end

    s = str2double(tok{1});
    m = str2double(tok{2});

    if m >= 1 && m <= 10

        archivos{end+1,1} = lista(k).name;
        sujetos(end+1,1) = s;
        muestras(end+1,1) = m;

    end
end

[~,orden] = sortrows([sujetos,muestras],[1 2]);

archivos = archivos(orden);
sujetos = sujetos(orden);
muestras = muestras(orden);

N = numel(archivos);

fprintf('Se encontraron %d muestras válidas.\n',N);

for k = 1:N
    fprintf('  %3d) S%d_%d -> %s\n', ...
        k,sujetos(k),muestras(k),archivos{k});
end

if N == 0
    error('No se encontraron archivos .mat válidos en: %s', mat_dir);
end

%% 4. LOAD REFERENCE VALUES

[RR_ref,HR_ref] = cargar_referencias( ...
    archivo_referencias,hoja_referencias,sujetos,muestras);

if nnz(isfinite(RR_ref)) == 0 || nnz(isfinite(HR_ref)) == 0
    error('Reference values could not be loaded correctly.');
end

fprintf('RR references: %d\n',nnz(isfinite(RR_ref)));
fprintf('HR references: %d\n',nnz(isfinite(HR_ref)));

%% 5. PREALLOCATE RESULTS

RR_basico = nan(N,1);
HR_basico = nan(N,1);

RR_ECHO = nan(N,1);
HR_ECHO = nan(N,1);

Estado_basico = repmat({''},N,1);
Estado_ECHO = repmat({''},N,1);

Error_frontend = repmat({''},N,1);
Error_basico = repmat({''},N,1);
Error_ECHO = repmat({''},N,1);

%% 6. PROCESS ALL RECORDINGS

for k = 1:N

    fprintf('\n[%d/%d] %s\n', ...
        k,N,archivos{k});

    try

        %% Load MAT

        archivo_mat = fullfile(mat_dir,archivos{k});
        S = load(archivo_mat);

        if isfield(S,'rx_continuous')
            rx = S.rx_continuous;
        elseif isfield(S,'rx')
            rx = S.rx;
        else
            error('Missing rx_continuous or rx.');
        end

        if ~isfield(S,'cfg')
            error('Missing cfg.');
        end

        cfg = S.cfg;
        cfg.debug_plots = false;

        clear S

        %% Common digital front-end

        [iq,Fs] = frontend_dsp(rx,cfg);

        clear rx cfg

        %% Common physiological filter design

        dHP = designfilt('highpassiir', ...
            'FilterOrder',4, ...
            'HalfPowerFrequency',0.04, ...
            'SampleRate',Fs);

        dLP_rr = designfilt('lowpassiir', ...
            'FilterOrder',4, ...
            'HalfPowerFrequency',0.8, ...
            'SampleRate',Fs);

    catch ME

        Error_frontend{k} = ME.message;
        Estado_basico{k} = 'ERROR_FRONTEND';
        Estado_ECHO{k} = 'ERROR_FRONTEND';

        fprintf('Frontend error: %s\n',ME.message);

        continue;
    end

    %% 6A. COMPLETE ECHO PIPELINE

    try

        % Suppress diagnostic console output.
        salida = evalc([ ...
            '[rr_echo,hr_echo] = processing_vital_signs(' ...
            'iq,Fs,dHP,dLP_rr);']);

        RR_ECHO(k) = rr_echo;
        HR_ECHO(k) = hr_echo;

        if isfinite(rr_echo)
            Estado_ECHO{k} = 'RR_FINITE';
        else
            Estado_ECHO{k} = 'RR_NaN';
        end

        if ~isfinite(hr_echo)
            Estado_ECHO{k} = [Estado_ECHO{k} '_HR_NaN'];
        else
            Estado_ECHO{k} = [Estado_ECHO{k} '_HR_FINITE'];
        end

    catch ME

        Error_ECHO{k} = ME.message;
        Estado_ECHO{k} = 'ERROR_ECHO';

    end

    %% 6B. CONVENTIONAL BASELINE

    try

        [rr_base,hr_base] = estimar_baseline( ...
            iq,Fs,dHP,dLP_rr);

        RR_basico(k) = rr_base;
        HR_basico(k) = hr_base;

        if isfinite(rr_base) && isfinite(hr_base)
            Estado_basico{k} = 'RR_HR_FINITE';
        else
            Estado_basico{k} = 'PARTIAL_OR_NO_ESTIMATE';
        end

    catch ME

        Error_basico{k} = ME.message;
        Estado_basico{k} = 'ERROR_BASELINE';

    end

    clear iq dHP dLP_rr

    fprintf('Baseline RR: %.2f rpm | HR: %.2f bpm\n', ...
        RR_basico(k),HR_basico(k));

    fprintf('ECHO RR: %.2f rpm | HR: %.2f bpm\n', ...
        RR_ECHO(k),HR_ECHO(k));

end

%% 7. DETAILED RESULTS

Captura = cell(N,1);

for k = 1:N
    Captura{k} = sprintf('S%d_%d',sujetos(k),muestras(k));
end

Detalle = table( ...
    Captura,archivos,sujetos,muestras, ...
    RR_ref,HR_ref, ...
    RR_basico,HR_basico, ...
    RR_ECHO,HR_ECHO, ...
    Estado_basico,Estado_ECHO, ...
    Error_frontend,Error_basico,Error_ECHO, ...
    'VariableNames',{ ...
    'Captura','Archivo','Participante','Muestra', ...
    'RR_referencia','HR_referencia', ...
    'RR_basico','HR_basico', ...
    'RR_ECHO','HR_ECHO', ...
    'Estado_basico','Estado_ECHO', ...
    'Error_frontend','Error_basico','Error_ECHO'});

%% 8. OVERALL METRICS

[nRRref,nRRb,covRRb,maeRRb,rmseRRb] = ...
    metricas(RR_basico,RR_ref);

[~,nRRe,covRRe,maeRRe,rmseRRe] = ...
    metricas(RR_ECHO,RR_ref);

[nHRref,nHRb,covHRb,maeHRb,rmseHRb] = ...
    metricas(HR_basico,HR_ref);

[~,nHRe,covHRe,maeHRe,rmseHRe] = ...
    metricas(HR_ECHO,HR_ref);

Metodo = {'Conventional';'ECHO'};

Resumen = table( ...
    Metodo, ...
    repmat(N,2,1), ...
    repmat(nRRref,2,1), ...
    [nnz(isfinite(RR_basico));nnz(isfinite(RR_ECHO))], ...
    [nRRb;nRRe], ...
    [covRRb;covRRe], ...
    [maeRRb;maeRRe], ...
    [rmseRRb;rmseRRe], ...
    repmat(nHRref,2,1), ...
    [nnz(isfinite(HR_basico));nnz(isfinite(HR_ECHO))], ...
    [nHRb;nHRe], ...
    [covHRb;covHRe], ...
    [maeHRb;maeHRe], ...
    [rmseHRb;rmseHRe], ...
    'VariableNames',{ ...
    'Metodo','Total_capturas', ...
    'RR_referencias','RR_salidas_finitas', ...
    'RR_pares','RR_cobertura_pct','RR_MAE','RR_RMSE', ...
    'HR_referencias','HR_salidas_finitas', ...
    'HR_pares','HR_cobertura_pct','HR_MAE','HR_RMSE'});

%% 9. COMMON ACCEPTED SUBSET

% RR: finite reference and finite estimates from both methods.
maskRR = isfinite(RR_ref) & ...
         isfinite(RR_basico) & ...
         isfinite(RR_ECHO);

% HR: finite reference and finite estimates from both methods.
maskHR = isfinite(HR_ref) & ...
         isfinite(HR_basico) & ...
         isfinite(HR_ECHO);

eRRb = RR_basico(maskRR)-RR_ref(maskRR);
eRRe = RR_ECHO(maskRR)-RR_ref(maskRR);

eHRb = HR_basico(maskHR)-HR_ref(maskHR);
eHRe = HR_ECHO(maskHR)-HR_ref(maskHR);

Variable = {'RR';'RR';'HR';'HR'};
Metodo_comun = {'Conventional';'ECHO';'Conventional';'ECHO'};

N_comun = [nnz(maskRR);nnz(maskRR);nnz(maskHR);nnz(maskHR)];

MAE = [ ...
    mean(abs(eRRb)); ...
    mean(abs(eRRe)); ...
    mean(abs(eHRb)); ...
    mean(abs(eHRe))];

RMSE = [ ...
    sqrt(mean(eRRb.^2)); ...
    sqrt(mean(eRRe.^2)); ...
    sqrt(mean(eHRb.^2)); ...
    sqrt(mean(eHRe.^2))];

Resumen_comun = table( ...
    Variable,Metodo_comun,N_comun,MAE,RMSE, ...
    'VariableNames',{'Variable','Metodo','N_comun','MAE','RMSE'});

%% 10. EXPORT RESULTS

archivo_salida = fullfile( ...
    analysis_dir,'comparation_ECHO_vs_basic.xlsx');

if isfile(archivo_salida)
    delete(archivo_salida);
end

writetable(Detalle,archivo_salida,'Sheet','Detalle');

writetable(Resumen,archivo_salida,'Sheet','Resumen_total');

writetable(Resumen_comun,archivo_salida,'Sheet','Subconjunto_comun');

save(fullfile(analysis_dir,'comparation_ECHO_vs_basic.mat'), ...
    'Detalle','Resumen','Resumen_comun', ...
    'RR_basico','HR_basico','RR_ECHO','HR_ECHO', ...
    'RR_ref','HR_ref','maskRR','maskHR');

%% 11. DISPLAY RESULTS

fprintf('\n============================================\n');
fprintf(' OVERALL COMPARISON\n');
fprintf('============================================\n');

disp(Resumen);

fprintf('\n============================================\n');
fprintf(' COMMON ACCEPTED SUBSET\n');
fprintf('============================================\n');

disp(Resumen_comun);

fprintf('\nRR common recordings: %d\n',nnz(maskRR));
fprintf('HR common recordings: %d\n',nnz(maskHR));

fprintf('\nFiles saved in:\n%s\n',analysis_dir);

fprintf('\nCOMPARISON COMPLETED.\n');


%% =========================================================================
% LOCAL FUNCTIONS
% =========================================================================

function [rr,bpm] = estimar_baseline(iq,Fs,dHP,dLP_rr)

    iq = iq(:);

    if isempty(iq) || any(~isfinite(iq))
        error('Invalid baseband I/Q signal.');
    end

    % -----------------------------------------------------
    % 1. Conventional arctangent phase demodulation
    % -----------------------------------------------------

    phi = unwrap(angle(iq));

    % Remove constant phase offset only.
    phi = phi-mean(phi);

    % -----------------------------------------------------
    % 2. High-pass filtering
    % -----------------------------------------------------

    x_hp = filtfilt(dHP,phi);

    % -----------------------------------------------------
    % 3. Respiratory filtering
    % -----------------------------------------------------

    x_rr = filtfilt(dLP_rr,x_hp);

    % -----------------------------------------------------
    % 4. Cardiac band-pass filtering
    % -----------------------------------------------------

    dHR = designfilt('bandpassiir', ...
        'FilterOrder',4, ...
        'HalfPowerFrequency1',55/60, ...
        'HalfPowerFrequency2',160/60, ...
        'SampleRate',Fs);

    x_hr = filtfilt(dHR,x_hp);

    % -----------------------------------------------------
    % 5. Remove edge transients
    % -----------------------------------------------------

    dur_s = numel(phi)/Fs;

    trim_s = 5;

    if dur_s < 45
        trim_s = max(1.2,0.10*dur_s);
    end

    trim_s = max(1.5,min(trim_s,0.12*dur_s));

    n_trim = round(trim_s*Fs);

    if numel(x_hp) > 2*n_trim+round(10*Fs)
        keep = (n_trim+1):(numel(x_hp)-n_trim);
    else
        keep = 1:numel(x_hp);
    end

    x_rr = x_rr(keep);
    x_hr = x_hr(keep);

    % -----------------------------------------------------
    % 6. FFT respiratory-rate estimation
    % -----------------------------------------------------

    f_rr = fft_peak_baseline(x_rr,Fs,6/60,45/60);

    % -----------------------------------------------------
    % 7. FFT heart-rate estimation
    % -----------------------------------------------------

    f_hr = fft_peak_baseline(x_hr,Fs,55/60,160/60);

    rr = 60*f_rr;
    bpm = 60*f_hr;

end


function f0 = fft_peak_baseline(x,Fs,fmin,fmax)

    x = x(:);

    f0 = NaN;

    N = numel(x);

    if N < 4
        return;
    end

    % Remove DC component.
    x = x-mean(x);

    % Hamming window and zero-padded FFT.
    Nfft = 2^nextpow2(max(4096,8*N));

    X = fft(x.*hamming(N),Nfft);

    K = floor(Nfft/2)+1;

    P = abs(X(1:K));

    f = (0:K-1)'*Fs/Nfft;

    % Physiological frequency interval.
    mask = f >= fmin & f <= fmax;

    idx = find(mask);

    if isempty(idx)
        return;
    end

    % Select the strongest spectral component.
    [~,ii] = max(P(idx));

    k = idx(ii);

    % Parabolic interpolation.
    delta = 0;

    if k > 1 && k < K

        al = P(k-1);
        be = P(k);
        ga = P(k+1);

        den = al-2*be+ga;

        if abs(den) > 1e-12

            delta = 0.5*(al-ga)/den;

            delta = max(-0.5,min(0.5,delta));

        end
    end

    f0 = f(k)+delta*(Fs/Nfft);

end


function [rrReal,hrReal] = cargar_referencias( ...
    nombreArchivo,nombreHoja,sujetos,muestras)

    n = numel(sujetos);

    rrReal = nan(n,1);
    hrReal = nan(n,1);

    C = readcell(nombreArchivo,'Sheet',nombreHoja);

    mapa = containers.Map( ...
        'KeyType','char','ValueType','any');

    for i = 2:size(C,1)

        if size(C,2) < 3 || isempty(C{i,1})
            continue;
        end

        id = strtrim(char(string(C{i,1})));

        tok = regexp(id,'^([1-8])_(\d+)$', ...
            'tokens','once');

        if isempty(tok)
            continue;
        end

        rr = a_numero(C{i,2});
        hr = a_numero(C{i,3});

        mapa(id) = [rr,hr];

    end

    for k = 1:n

        id = sprintf('%d_%d',sujetos(k),muestras(k));

        if isKey(mapa,id)

            vals = mapa(id);

            rrReal(k) = vals(1);
            hrReal(k) = vals(2);

        end
    end

end


function x = a_numero(v)

    x = NaN;

    if isnumeric(v) && isscalar(v) && isfinite(v)

        x = double(v);

    elseif ischar(v) || isstring(v)

        y = str2double(strtrim(string(v)));

        if isscalar(y) && isfinite(y)
            x = double(y);
        end

    end

end


function [nRef,nValid,covPct,MAE,RMSE] = metricas(est,ref)

    idxRef = isfinite(ref);
    idxValid = idxRef & isfinite(est);

    nRef = nnz(idxRef);
    nValid = nnz(idxValid);

    covPct = NaN;
    MAE = NaN;
    RMSE = NaN;

    if nRef > 0
        covPct = 100*nValid/nRef;
    end

    if nValid > 0

        e = est(idxValid)-ref(idxValid);

        MAE = mean(abs(e));
        RMSE = sqrt(mean(e.^2));

    end

end
