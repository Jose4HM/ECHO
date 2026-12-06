%% ECHO - Estudio de ablacion
% Ejecutar desde el proyecto ECHO. Las capturas deben estar en ../data
% respecto a este script y llamarse S<participante>_<muestra>.mat.
% El archivo ECHO_samples.xlsx, hoja Samples, debe contener:
%   1) ID (por ejemplo 1_1 o S1_1), 2) RR real y 3) HR real.
% Este benchmark usa exclusivamente processing_vital_signs.m. No modifica
% las capturas, el procesador ni resultados previos.

clear; clc;

scriptFolder = fileparts(mfilename('fullpath'));
projectFolder = fileparts(scriptFolder);
archivo_referencias = '';
candidatos_referencias = { ...
    fullfile(scriptFolder,'ECHO_samples.xlsx'), ...
    fullfile(projectFolder,'ECHO_samples.xlsx')};
for ir = 1:numel(candidatos_referencias)
    if isfile(candidatos_referencias{ir})
        archivo_referencias = candidatos_referencias{ir};
        break;
    end
end
hoja_referencias = 'Samples';

%% 1. Detectar todas las capturas existentes

carpeta_mats = fullfile(scriptFolder, '..', 'data');
lista = dir(fullfile(carpeta_mats, 'S*.mat'));
archivos = {};
sujetos = [];
muestras = [];

for k = 1:numel(lista)
    tok = regexp(lista(k).name, '^S(\d+)_(\d+)\.mat$', 'tokens', 'once');
    if isempty(tok), continue; end

    s = str2double(tok{1});
    m = str2double(tok{2});
    if ~isfinite(s) || ~isfinite(m) || s < 1 || m < 1, continue; end

    archivos{end+1,1} = lista(k).name; %#ok<SAGROW>
    sujetos(end+1,1) = s; %#ok<SAGROW>
    muestras(end+1,1) = m; %#ok<SAGROW>
end

if isempty(archivos)
    error('No se encontraron capturas S<participante>_<muestra>.mat en %s.', ...
        carpeta_mats);
end

[~, ord] = sortrows([sujetos, muestras]);
archivos = archivos(ord);
sujetos = sujetos(ord);
muestras = muestras(ord);
N = numel(archivos);

fprintf('Capturas encontradas: %d\n', N);

%% 2. Definir las tres variantes

nombres_variantes = { ...
    'Base_ECHO', ...
    'Sin_correccion_portadora', ...
    'Centro_IQ_estatico_Kasa'};

nV = numel(nombres_variantes);
opciones = { ...
    struct('use_carrier_correction', true,  'use_dynamic_center', true); ...
    struct('use_carrier_correction', false, 'use_dynamic_center', true); ...
    struct('use_carrier_correction', true,  'use_dynamic_center', false)};

%% 3. Cargar referencias reales si el Excel esta disponible

RR_real_captura = nan(N,1);
HR_real_captura = nan(N,1);
if ~isempty(archivo_referencias) && isfile(archivo_referencias)
    [RR_real_captura, HR_real_captura] = cargar_referencias( ...
        archivo_referencias, hoja_referencias, sujetos, muestras);
    fprintf('Referencias cargadas desde: %s | hoja: %s\n', ...
        archivo_referencias, hoja_referencias);
else
    warning(['No se encontro ECHO_samples.xlsx. Se ejecutara la ablacion, ' ...
        'pero las metricas de error requeriran referencias.']);
end

%% 4. Reservar resultados (una fila por captura y variante)

M = N*nV;
Archivo = cell(M,1);
Participante = nan(M,1);
Muestra = nan(M,1);
Variante = cell(M,1);
RR_real = nan(M,1);
HR_real = nan(M,1);
RR_rpm = nan(M,1);
HR_bpm = nan(M,1);

% Campos exactos devueltos por info.
rr_candidate_rpm = nan(M,1);
rr_low_confidence = nan(M,1);
rr_prominence = nan(M,1);
rr_score_ratio = nan(M,1);
rr_window_rpm = cell(M,1);
rr_window_prominence = cell(M,1);
rr_window_agreement = nan(M,1);
rr_amplitude_ratio = nan(M,1);
rr_consensus_prominence = nan(M,1);
rr_signal_rms_rad = nan(M,1);

hr_candidate_bpm = nan(M,1);
hr_low_confidence = nan(M,1);
hr_prominence = nan(M,1);
hr_score_ratio = nan(M,1);
hr_spectral_bpm_raw = nan(M,1);
hr_spectral_bpm_fundamental = nan(M,1);
hr_subharmonic_ratio = nan(M,1);
hr_autocorr_bpm = nan(M,1);
hr_autocorr_peak = nan(M,1);
hr_folded_bpm = nan(M,1);
hr_folded_agreement = nan(M,1);
hr_folded_spread = nan(M,1);
hr_signal_rms_rad = nan(M,1);
hr_fusion_count = nan(M,1);
hr_window_bpm = cell(M,1);
hr_agreement = nan(M,1);

center_offset_ratio = nan(M,1);
arc_span_rad = nan(M,1);
circle_radius = nan(M,1);
carrier_offset_hz = nan(M,1);
lo_drift_pp_rad = nan(M,1);

% info.ablation se conserva completo en el MAT y se aplana para Excel.
info_ablation = cell(M,1);
use_carrier_correction = nan(M,1);
use_dynamic_center = nan(M,1);

Estado_RR = repmat({''},M,1);
Estado_HR = repmat({''},M,1);
Estado = repmat({''},M,1);
Error = repmat({''},M,1);

%% 5. Procesar cada captura con el mismo frontend

for k = 1:N
    fprintf('\n[%d/%d] %s\n', k, N, archivos{k});

    try
        S = load(fullfile(carpeta_mats, archivos{k}));
        if isfield(S,'rx_continuous')
            rx = S.rx_continuous;
        elseif isfield(S,'rx')
            rx = S.rx;
        else
            error('El MAT no contiene rx_continuous ni rx.');
        end
        if ~isfield(S,'cfg')
            error('El MAT no contiene cfg.');
        end
        cfg = S.cfg;
        cfg.debug_plots = false;
        clear S

        [iq, Fs] = frontend_dsp(rx, cfg);
        clear rx

        dHP = designfilt('highpassiir', ...
            'FilterOrder',4, ...
            'HalfPowerFrequency',0.04, ...
            'SampleRate',Fs);
        dLP_rr = designfilt('lowpassiir', ...
            'FilterOrder',4, ...
            'HalfPowerFrequency',0.8, ...
            'SampleRate',Fs);

        for v = 1:nV
            r = (k-1)*nV + v;
            Archivo{r} = archivos{k};
            Participante(r) = sujetos(k);
            Muestra(r) = muestras(k);
            Variante{r} = nombres_variantes{v};
            RR_real(r) = RR_real_captura(k);
            HR_real(r) = HR_real_captura(k);

            try
                % evalc solo suprime la salida diagnostica del procesador.
                evalc(['[rr, hr, info] = processing_vital_signs(' ...
                    'iq, Fs, dHP, dLP_rr, opciones{v});']);

                RR_rpm(r) = escalar_o_nan(rr);
                HR_bpm(r) = escalar_o_nan(hr);

                rr_candidate_rpm(r) = campo_num(info,'rr_candidate_rpm');
                rr_low_confidence(r) = campo_num(info,'rr_low_confidence');
                rr_prominence(r) = campo_num(info,'rr_prominence');
                rr_score_ratio(r) = campo_num(info,'rr_score_ratio');
                rr_window_rpm{r} = campo_vector(info,'rr_window_rpm');
                rr_window_prominence{r} = campo_vector(info,'rr_window_prominence');
                rr_window_agreement(r) = campo_num(info,'rr_window_agreement');
                rr_amplitude_ratio(r) = campo_num(info,'rr_amplitude_ratio');
                rr_consensus_prominence(r) = campo_num(info,'rr_consensus_prominence');
                rr_signal_rms_rad(r) = campo_num(info,'rr_signal_rms_rad');

                hr_candidate_bpm(r) = campo_num(info,'hr_candidate_bpm');
                hr_low_confidence(r) = campo_num(info,'hr_low_confidence');
                hr_prominence(r) = campo_num(info,'hr_prominence');
                hr_score_ratio(r) = campo_num(info,'hr_score_ratio');
                hr_spectral_bpm_raw(r) = campo_num(info,'hr_spectral_bpm_raw');
                hr_spectral_bpm_fundamental(r) = ...
                    campo_num(info,'hr_spectral_bpm_fundamental');
                hr_subharmonic_ratio(r) = campo_num(info,'hr_subharmonic_ratio');
                hr_autocorr_bpm(r) = campo_num(info,'hr_autocorr_bpm');
                hr_autocorr_peak(r) = campo_num(info,'hr_autocorr_peak');
                hr_folded_bpm(r) = campo_num(info,'hr_folded_bpm');
                hr_folded_agreement(r) = campo_num(info,'hr_folded_agreement');
                hr_folded_spread(r) = campo_num(info,'hr_folded_spread');
                hr_signal_rms_rad(r) = campo_num(info,'hr_signal_rms_rad');
                hr_fusion_count(r) = campo_num(info,'hr_fusion_count');
                hr_window_bpm{r} = campo_vector(info,'hr_window_bpm');
                hr_agreement(r) = campo_num(info,'hr_agreement');

                center_offset_ratio(r) = campo_num(info,'center_offset_ratio');
                arc_span_rad(r) = campo_num(info,'arc_span_rad');
                circle_radius(r) = campo_num(info,'circle_radius');
                carrier_offset_hz(r) = campo_num(info,'carrier_offset_hz');
                lo_drift_pp_rad(r) = campo_num(info,'lo_drift_pp_rad');

                if isfield(info,'ablation') && isstruct(info.ablation)
                    info_ablation{r} = info.ablation;
                    use_carrier_correction(r) = ...
                        campo_num(info.ablation,'use_carrier_correction');
                    use_dynamic_center(r) = ...
                        campo_num(info.ablation,'use_dynamic_center');
                end

                Estado_RR{r} = clasificar_estado( ...
                    RR_rpm(r), rr_candidate_rpm(r), rr_low_confidence(r));
                Estado_HR{r} = clasificar_estado( ...
                    HR_bpm(r), hr_candidate_bpm(r), hr_low_confidence(r));

                % Estado general legado, conservado para consumidores existentes.
                if isfinite(HR_bpm(r))
                    Estado{r} = 'HR_ACEPTADA';
                else
                    Estado{r} = 'HR_NaN';
                end
            catch MEv
                Estado{r} = 'ERROR';
                Error{r} = MEv.message;
                Estado_RR{r} = 'ERROR_PROCESAMIENTO';
                Estado_HR{r} = 'ERROR_PROCESAMIENTO';
            end
        end

        clear iq dHP dLP_rr
    catch ME
        for v = 1:nV
            r = (k-1)*nV + v;
            Archivo{r} = archivos{k};
            Participante(r) = sujetos(k);
            Muestra(r) = muestras(k);
            Variante{r} = nombres_variantes{v};
            RR_real(r) = RR_real_captura(k);
            HR_real(r) = HR_real_captura(k);
            Estado{r} = 'ERROR_FRONTEND';
            Error{r} = ME.message;
            Estado_RR{r} = 'ERROR_PROCESAMIENTO';
            Estado_HR{r} = 'ERROR_PROCESAMIENTO';
        end
    end

    % % Respaldo incremental. Las cantidades se dimensionan con N y nV.
    % save('evaluate_ablation_echo_progress.mat', ...
    %     'archivos','sujetos','muestras','nombres_variantes','opciones','N','nV', ...
    %     'Archivo','Participante','Muestra','Variante','RR_real','HR_real', ...
    %     'RR_rpm','HR_bpm', ...
    %     'rr_candidate_rpm','rr_low_confidence','rr_prominence','rr_score_ratio', ...
    %     'rr_window_rpm','rr_window_prominence','rr_window_agreement', ...
    %     'rr_amplitude_ratio','rr_consensus_prominence','rr_signal_rms_rad', ...
    %     'hr_candidate_bpm','hr_low_confidence','hr_prominence','hr_score_ratio', ...
    %     'hr_spectral_bpm_raw','hr_spectral_bpm_fundamental', ...
    %     'hr_subharmonic_ratio','hr_autocorr_bpm','hr_autocorr_peak', ...
    %     'hr_folded_bpm','hr_folded_agreement','hr_folded_spread', ...
    %     'hr_signal_rms_rad','hr_fusion_count','hr_window_bpm','hr_agreement', ...
    %     'center_offset_ratio','arc_span_rad','circle_radius', ...
    %     'carrier_offset_hz','lo_drift_pp_rad','info_ablation', ...
    %     'use_carrier_correction','use_dynamic_center', ...
    %     'Estado_RR','Estado_HR','Estado','Error','k');
end

%% 6. Exportar resultados detallados

% Excel no representa vectores dentro de una celda de tabla de forma
% portable; se exportan como listas y se conservan numericos en el MAT.
rr_window_rpm_excel = vectores_a_texto(rr_window_rpm);
rr_window_prominence_excel = vectores_a_texto(rr_window_prominence);
hr_window_bpm_excel = vectores_a_texto(hr_window_bpm);

Resultados = table( ...
    Archivo, Participante, Muestra, Variante, RR_real, HR_real, RR_rpm, HR_bpm, ...
    rr_candidate_rpm, rr_low_confidence, rr_prominence, rr_score_ratio, ...
    rr_window_rpm_excel, rr_window_prominence_excel, rr_window_agreement, ...
    rr_amplitude_ratio, rr_consensus_prominence, rr_signal_rms_rad, ...
    hr_candidate_bpm, hr_low_confidence, hr_prominence, hr_score_ratio, ...
    hr_spectral_bpm_raw, hr_spectral_bpm_fundamental, hr_subharmonic_ratio, ...
    hr_autocorr_bpm, hr_autocorr_peak, hr_folded_bpm, hr_folded_agreement, ...
    hr_folded_spread, hr_signal_rms_rad, hr_fusion_count, ...
    hr_window_bpm_excel, hr_agreement, center_offset_ratio, arc_span_rad, ...
    circle_radius, carrier_offset_hz, lo_drift_pp_rad, ...
    use_carrier_correction, use_dynamic_center, ...
    Estado_RR, Estado_HR, Estado, Error, ...
    'VariableNames', { ...
    'Archivo','Participante','Muestra','Variante','RR_real','HR_real','RR_rpm','HR_bpm', ...
    'rr_candidate_rpm','rr_low_confidence','rr_prominence','rr_score_ratio', ...
    'rr_window_rpm','rr_window_prominence','rr_window_agreement', ...
    'rr_amplitude_ratio','rr_consensus_prominence','rr_signal_rms_rad', ...
    'hr_candidate_bpm','hr_low_confidence','hr_prominence','hr_score_ratio', ...
    'hr_spectral_bpm_raw','hr_spectral_bpm_fundamental','hr_subharmonic_ratio', ...
    'hr_autocorr_bpm','hr_autocorr_peak','hr_folded_bpm','hr_folded_agreement', ...
    'hr_folded_spread','hr_signal_rms_rad','hr_fusion_count', ...
    'hr_window_bpm','hr_agreement','center_offset_ratio','arc_span_rad', ...
    'circle_radius','carrier_offset_hz','lo_drift_pp_rad', ...
    'use_carrier_correction','use_dynamic_center', ...
    'Estado_RR','Estado_HR','Estado','Error'});


%% 7. Resumen de error, cobertura y estados independientes

VarianteResumen = cell(nV,1);
Capturas = zeros(nV,1);
HR_aceptadas = zeros(nV,1);
HR_rechazadas = zeros(nV,1);
HR_rechazadas_baja_confianza = zeros(nV,1);
HR_sin_candidato_valido = zeros(nV,1);
HR_referencias = zeros(nV,1);
HR_cobertura_ref_pct = nan(nV,1);
HR_MAE_bpm = nan(nV,1);
HR_RMSE_bpm = nan(nV,1);
RR_aceptadas = zeros(nV,1);
RR_rechazadas = zeros(nV,1);
RR_rechazadas_baja_confianza = zeros(nV,1);
RR_sin_candidato_valido = zeros(nV,1);
RR_referencias = zeros(nV,1);
RR_cobertura_ref_pct = nan(nV,1);
RR_MAE_rpm = nan(nV,1);
RR_RMSE_rpm = nan(nV,1);
Errores_ejecucion = zeros(nV,1);

for v = 1:nV
    idx = strcmp(Variante,nombres_variantes{v});
    VarianteResumen{v} = nombres_variantes{v};
    Capturas(v) = nnz(idx);

    HR_aceptadas(v) = nnz(idx & strcmp(Estado_HR,'ACEPTADA'));
    HR_rechazadas_baja_confianza(v) = ...
        nnz(idx & strcmp(Estado_HR,'RECHAZADA_BAJA_CONFIANZA'));
    HR_sin_candidato_valido(v) = ...
        nnz(idx & strcmp(Estado_HR,'SIN_CANDIDATO_VALIDO'));
    HR_rechazadas(v) = HR_rechazadas_baja_confianza(v) + ...
        HR_sin_candidato_valido(v);

    RR_aceptadas(v) = nnz(idx & strcmp(Estado_RR,'ACEPTADA'));
    RR_rechazadas_baja_confianza(v) = ...
        nnz(idx & strcmp(Estado_RR,'RECHAZADA_BAJA_CONFIANZA'));
    RR_sin_candidato_valido(v) = ...
        nnz(idx & strcmp(Estado_RR,'SIN_CANDIDATO_VALIDO'));
    RR_rechazadas(v) = RR_rechazadas_baja_confianza(v) + ...
        RR_sin_candidato_valido(v);

    Errores_ejecucion(v) = nnz(idx & strcmp(Estado,'ERROR')) + ...
        nnz(idx & strcmp(Estado,'ERROR_FRONTEND'));

    hRef = idx & isfinite(HR_real);
    hEval = hRef & isfinite(HR_bpm);
    HR_referencias(v) = nnz(hRef);
    if any(hRef)
        HR_cobertura_ref_pct(v) = 100*nnz(hEval)/nnz(hRef);
    end
    if any(hEval)
        e = HR_bpm(hEval)-HR_real(hEval);
        HR_MAE_bpm(v) = mean(abs(e));
        HR_RMSE_bpm(v) = sqrt(mean(e.^2));
    end

    rRef = idx & isfinite(RR_real);
    rEval = rRef & isfinite(RR_rpm);
    RR_referencias(v) = nnz(rRef);
    if any(rRef)
        RR_cobertura_ref_pct(v) = 100*nnz(rEval)/nnz(rRef);
    end
    if any(rEval)
        e = RR_rpm(rEval)-RR_real(rEval);
        RR_MAE_rpm(v) = mean(abs(e));
        RR_RMSE_rpm(v) = sqrt(mean(e.^2));
    end
end

Resumen = table(VarianteResumen, Capturas, ...
    HR_aceptadas, HR_rechazadas, HR_rechazadas_baja_confianza, ...
    HR_sin_candidato_valido, HR_referencias, HR_cobertura_ref_pct, ...
    HR_MAE_bpm, HR_RMSE_bpm, ...
    RR_aceptadas, RR_rechazadas, RR_rechazadas_baja_confianza, ...
    RR_sin_candidato_valido, RR_referencias, RR_cobertura_ref_pct, ...
    RR_MAE_rpm, RR_RMSE_rpm, Errores_ejecucion);

resultsFile = fullfile(scriptFolder,'M1_results_ablation_ECHO.xlsx');
stagedFile = [tempname(scriptFolder) '.xlsx'];
writetable(Resultados,stagedFile,'Sheet','Resultados');
writetable(Resumen,stagedFile,'Sheet','Resumen');
[moved,message] = movefile(stagedFile,resultsFile,'f');
assert(moved,'ECHO:M1ExportFailed','%s',message);

fprintf('\n========== RESUMEN ABLACION ECHO ==========\n');
disp(Resumen);
fprintf('Archivos generados:\n');
fprintf('  %s\n',resultsFile);
% fprintf('  evaluate_ablation_echo_progress.mat\n');

%% Funciones auxiliares locales

function valor = escalar_o_nan(x)
    valor = NaN;
    if (isnumeric(x) || islogical(x)) && isscalar(x) && ~isempty(x)
        valor = double(x);
    end
end

function valor = campo_num(info,campo)
    valor = NaN;
    if isstruct(info) && isfield(info,campo)
        valor = escalar_o_nan(info.(campo));
    end
end

function valor = campo_vector(info,campo)
    valor = [];
    if isstruct(info) && isfield(info,campo)
        x = info.(campo);
        if (isnumeric(x) || islogical(x)) && isvector(x)
            valor = double(x(:)).';
        end
    end
end

function texto = vectores_a_texto(valores)
    texto = strings(numel(valores),1);
    for i = 1:numel(valores)
        x = valores{i};
        if isempty(x)
            texto(i) = "";
        else
            piezas = compose('%.15g',x(:).');
            texto(i) = strjoin(piezas, ';');
        end
    end
end

function [rrReal, hrReal] = cargar_referencias(nombreArchivo, nombreHoja, sujetos, muestras)
    n = numel(sujetos);
    rrReal = nan(n,1);
    hrReal = nan(n,1);

    try
        C = readcell(nombreArchivo,'Sheet',nombreHoja);
    catch ME
        warning('No se pudieron leer referencias: %s', ME.message);
        return;
    end

    mapa = containers.Map('KeyType','char','ValueType','any');
    for i = 2:size(C,1)
        if size(C,2) < 3 || isempty(C{i,1}), continue; end
        id = strtrim(char(string(C{i,1})));
        tok = regexpi(id,'^S?(\d+)_(\d+)$','tokens','once');
        if isempty(tok), continue; end

        sujeto = str2double(tok{1});
        muestra = str2double(tok{2});
        if ~isfinite(sujeto) || ~isfinite(muestra) || ...
                sujeto < 1 || muestra < 1
            continue;
        end

        rr = a_numero(C{i,2});
        hr = a_numero(C{i,3});
        clave = sprintf('%d_%d',sujeto,muestra);
        mapa(clave) = [rr,hr];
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
        if isscalar(y) && isfinite(y), x = double(y); end
    end
end

function estado = clasificar_estado(estimacion, candidato, baja_confianza)
    if isfinite(estimacion)
        estado = 'ACEPTADA';
    elseif isfinite(candidato) && isfinite(baja_confianza) && ...
            baja_confianza ~= 0
        estado = 'RECHAZADA_BAJA_CONFIANZA';
    else
        % Incluye candidato finito + flag false + salida NaN: no se atribuye
        % el rechazo a baja confianza sin que el procesador lo indique.
        estado = 'SIN_CANDIDATO_VALIDO';
    end
end
