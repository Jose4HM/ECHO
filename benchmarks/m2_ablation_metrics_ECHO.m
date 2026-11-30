%% ECHO - Recalculo auditable de metricas y estudio de ablacion
% Requiere junto a este script:
%  1) results_ablation_ECHO.xlsx (hoja Resultados)
%  2) ECHO_samples.xlsx (hoja Samples) (Mismo de
%  m1_evaluar_ablacion_ECHO.m)
%
% NO procesa los archivos MAT ni cambia los algoritmos. Recalcula las
% metricas a partir de las salidas detalladas YA obtenidas en cada variante.
% No excluye valores finitos por tener errores altos.
% Calcula por separado HR y RR y sus subconjuntos comunes de aceptacion.
% Compatible con MATLAB reciente (readtable, writetable, unique, ismember).

clear; clc;

carpeta_script = fileparts(mfilename('fullpath'));
archivo_ablacion = fullfile(carpeta_script, 'results_ablation_ECHO.xlsx');
archivo_ref = fullfile(carpeta_script, 'ECHO_samples.xlsx');

assert(isfile(archivo_ablacion), 'No existe %s', archivo_ablacion);
assert(isfile(archivo_ref), 'No existe %s', archivo_ref);

A = readtable(archivo_ablacion, 'Sheet', 'Resultados', ...
    'TextType', 'string', 'VariableNamingRule', 'preserve');
C = readcell(archivo_ref, 'Sheet', 'Samples');

requeridasA = {'Archivo','Variante','HR_bpm','RR_rpm'};
assert(all(ismember(requeridasA, A.Properties.VariableNames)), ...
    'Faltan columnas en la hoja Resultados del archivo de ablacion.');
assert(size(C,2) >= 3, ...
    'La hoja Samples debe tener: identificador, RR real y HR real.');

A.Archivo = string(A.Archivo);
A.Variante = string(A.Variante);

% ECHO_samples.xlsx usa identificadores como 1_1. Convertirlos al formato
% S1_1.mat empleado por el archivo de ablacion. No se limita la cantidad
% de sujetos, muestras o capturas.
ids = strings(0,1);
RRref = zeros(0,1);
HRref = zeros(0,1);
for i = 2:size(C,1)
    if isempty(C{i,1}), continue; end
    id_muestra = strtrim(char(string(C{i,1})));
    tok = regexp(id_muestra, '^S?(\d+)_(\d+)(?:\.mat)?$', ...
        'tokens', 'once', 'ignorecase');
    if isempty(tok), continue; end

    rr = str2double(string(C{i,2}));
    hr = str2double(string(C{i,3}));
    ids(end+1,1) = "S" + string(tok{1}) + "_" + ...
        string(tok{2}) + ".mat";
    RRref(end+1,1) = rr;
    HRref(end+1,1) = hr;
end

assert(~isempty(ids), ...
    'No se encontraron identificadores validos en la hoja Samples.');
assert(numel(unique(ids))==numel(ids), ...
    'La hoja Samples contiene identificadores duplicados.');
assert(all(isfinite(HRref)) && all(isfinite(RRref)), ...
    'Todas las referencias HR y RR de ECHO_samples.xlsx deben ser numericas.');

% Orden fijo de capturas y variantes (incluye control del procesamiento
% original y copia de ablacion completa para comprobar equivalencia).
variantes = unique(A.Variante, 'stable');
nC = numel(ids);
nV = numel(variantes);

HR = nan(nC,nV);
RR = nan(nC,nV);
for v=1:nV
    filas = find(A.Variante==variantes(v));
    assert(numel(filas)==nC, ...
        'Variante %s: se esperaban %d filas, encontradas %d.', ...
        variantes(v), nC, numel(filas));
    archivosV = A.Archivo(filas);
    assert(numel(unique(archivosV))==nC, ...
        'La variante %s contiene capturas duplicadas.', variantes(v));
    [encontrado, posicion] = ismember(ids, archivosV);
    assert(all(encontrado), ...
        'Los identificadores de ECHO_samples no coinciden con la variante %s.', ...
        variantes(v));
    HR(:,v) = a_num(A.HR_bpm(filas(posicion)));
    RR(:,v) = a_num(A.RR_rpm(filas(posicion)));
end

idxOriginal = find(variantes=="Original_control",1);
assert(~isempty(idxOriginal), 'Falta Original_control en el archivo de ablacion.');

% Valores del pipeline original redondeados solo para facilitar la lectura
% y la comparacion con tablas publicadas. Las metricas usan precision plena.
HRoriginalRedondeado = round(HR(:,idxOriginal),1);
RRoriginalRedondeado = round(RR(:,idxOriginal),1);

% -------------------------------------------------------------------------
% 2) Metricas de cada variante sobre su subconjunto propio de salidas finitas
% -------------------------------------------------------------------------
Capturas = repmat(nC,nV,1);
Variante = variantes;
HR_aceptadas = zeros(nV,1);
HR_pares = zeros(nV,1);
HR_cobertura_pct = zeros(nV,1);
HR_MAE = nan(nV,1); HR_RMSE = nan(nV,1);
RR_aceptadas = zeros(nV,1);
RR_pares = zeros(nV,1);
RR_cobertura_pct = zeros(nV,1);
RR_MAE = nan(nV,1); RR_RMSE = nan(nV,1);

for v=1:nV
    [HR_aceptadas(v),HR_pares(v),HR_cobertura_pct(v), ...
        HR_MAE(v),HR_RMSE(v)] = evaluar(HR(:,v),HRref);
    [RR_aceptadas(v),RR_pares(v),RR_cobertura_pct(v), ...
        RR_MAE(v),RR_RMSE(v)] = evaluar(RR(:,v),RRref);
end

Resumen = table(Variante,Capturas,HR_aceptadas,HR_pares, ...
    HR_cobertura_pct,HR_MAE,HR_RMSE,RR_aceptadas,RR_pares, ...
    RR_cobertura_pct,RR_MAE,RR_RMSE);

% -------------------------------------------------------------------------
% 3) Subconjunto COMUN: interseccion de aceptadas en TODAS las variantes.
%    Se determina independientemente para HR y RR.
% -------------------------------------------------------------------------
comunHR = all(isfinite(HR),2) & isfinite(HRref);
comunRR = all(isfinite(RR),2) & isfinite(RRref);
nComunHR = nnz(comunHR);
nComunRR = nnz(comunRR);
assert(nComunHR>0 && nComunRR>0, ...
    'No existen capturas comunes finitas en HR o RR.');

HR_MAE_comun = nan(nV,1); HR_RMSE_comun = nan(nV,1);
RR_MAE_comun = nan(nV,1); RR_RMSE_comun = nan(nV,1);
for v=1:nV
    e = HR(comunHR,v)-HRref(comunHR);
    HR_MAE_comun(v)=mean(abs(e));
    HR_RMSE_comun(v)=sqrt(mean(e.^2));
    e = RR(comunRR,v)-RRref(comunRR);
    RR_MAE_comun(v)=mean(abs(e));
    RR_RMSE_comun(v)=sqrt(mean(e.^2));
end

Comun = table(Variante, repmat(nComunHR,nV,1), ...
    HR_MAE_comun,HR_RMSE_comun, repmat(nComunRR,nV,1), ...
    RR_MAE_comun,RR_RMSE_comun, ...
    'VariableNames', {'Variante','HR_n_comun','HR_MAE_comun', ...
    'HR_RMSE_comun','RR_n_comun','RR_MAE_comun','RR_RMSE_comun'});

% -------------------------------------------------------------------------
% 4) Exportar datos auditables y figuras HR/RR del original (sin NaN)
% -------------------------------------------------------------------------
Detalle = table(ids,HRref,RRref, ...
    HRoriginalRedondeado,RRoriginalRedondeado, ...
    comunHR,comunRR, ...
    'VariableNames', {'Archivo','HR_referencia','RR_referencia', ...
    'HR_original_redondeado','RR_original_redondeado', ...
    'Pertenece_comun_HR','Pertenece_comun_RR'});
for v=1:nV
    sufijo = matlab.lang.makeValidName(char(variantes(v)));
    Detalle.(['HR_' sufijo]) = HR(:,v);
    Detalle.(['RR_' sufijo]) = RR(:,v);
end

% writetable(Resumen,fullfile(carpeta_script, ...
%     'ECHO_ablacion_metricas_corregidas.csv'));
% writetable(Comun,fullfile(carpeta_script, ...
%     'ECHO_ablacion_comparacion_comun.csv'));
writetable(Detalle,fullfile(carpeta_script, ...
    'ECHO_ablation_detailed_captures.xlsx'), ...
    'Sheet','Detalle');

fprintf('\n=========== CADA VARIANTE: TODAS LAS ACEPTADAS ===========\n');
disp(Resumen);
fprintf('\n=========== MISMO SUBCONJUNTO PARA TODAS ===========\n');
fprintf('Capturas comunes: HR=%d de %d; RR=%d de %d\n', ...
    nComunHR,nC,nComunRR,nC);
disp(Comun);
fprintf('\nArchivos generados:\n');
% fprintf(' ECHO_ablacion_metricas_corregidas.csv\n');
% fprintf(' ECHO_ablacion_comparacion_comun.csv\n');
fprintf(' ECHO_ablation_detailed_captures.xlsx (hoja Detalle)\n');

%% Funciones auxiliares
function x=a_num(v)
    if isnumeric(v)
        x=double(v);
    else
        x=str2double(string(v));
    end
    x=x(:);
end
function [aceptadas,pares,cobertura,mae,rmse]=evaluar(est,ref)
    aceptadas=nnz(isfinite(est));
    validos=isfinite(est)&isfinite(ref);
    pares=nnz(validos);
    cobertura=100*aceptadas/numel(est);
    mae=NaN;rmse=NaN;
    if pares>0
        err=est(validos)-ref(validos);
        mae=mean(abs(err));
        rmse=sqrt(mean(err.^2));
    end
end
