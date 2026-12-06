function out = m2_ablation_metrics_ECHO(resultsFile, samplesFile, outputFile)
%M2_ABLATION_METRICS_ECHO Compara las variantes de ECHO en capturas comunes.
%   Ejecutar desde la carpeta benchmarks o indicar las rutas de entrada.
%   out = m2_ablation_metrics_ECHO(resultsFile, samplesFile, outputFile)
%   Cubre RR y HR por separado. La referencia y el universo de capturas
%   provienen de Samples. Delta = variante - base, en las unidades de la señal.
%   La hoja Detalle permite reproducir cada subconjunto y sus errores.

if nargin < 1 || isempty(resultsFile)
    resultsFile = fullfile(fileparts(mfilename('fullpath')), 'M1_results_ablation_ECHO.xlsx');
end
folder = fileparts(resultsFile);
if nargin < 2 || isempty(samplesFile)
    samplesFile = fullfile(folder, 'ECHO_samples.xlsx');
end
if nargin < 3 || isempty(outputFile)
    outputFile = fullfile(folder, 'M2_ECHO_ablation_detailed_captures.xlsx');
end

A = readtable(resultsFile, 'Sheet', 'Resultados', 'TextType', 'string');
S = readtable(samplesFile, 'Sheet', 'Samples', 'TextType', 'string', ...
    'VariableNamingRule', 'preserve');
assert(all(ismember({'Archivo','Variante','RR_rpm','HR_bpm'}, ...
    A.Properties.VariableNames)), 'M2:MissingColumns', ...
    'Resultados debe incluir Archivo, Variante, RR_rpm y HR_bpm.');
assert(all(ismember({'ID','REAL RR','REAL HR'},S.Properties.VariableNames)), ...
    'M2:MissingReferences', 'Samples debe incluir ID, REAL RR y REAL HR.');

ids = captureIds(S.ID);
files = captureIds(A.Archivo);
assert(~isempty(ids) && numel(unique(ids)) == numel(ids), ...
    'M2:DuplicateReferences', 'Samples debe contener IDs únicos.');
[known, captureRow] = ismember(files, ids);
assert(all(known), 'M2:UnknownCapture', 'Captura de M1 ausente en Samples: %s', ...
    strjoin(unique(files(~known)), ', '));

var = strtrim(string(A.Variante));
assert(all(~ismissing(var) & strlength(var) > 0), ...
    'M2:MissingVariant', 'Hay filas sin variante en M1.');
variants = unique(var, 'stable');
baselines = ["Base_ECHO", "Base_ablacion", "Original_control"];
base = find(ismember(baselines, variants),1);
assert(~isempty(base) && numel(variants) > 1, 'M2:MissingComparison', ...
    'Se requiere la variante base y al menos una variante de ablación.');
baseName = baselines(base);
variants = [baseName; variants(variants ~= baseName)];
n = numel(ids);
nv = numel(variants);
rowIndex = zeros(n,nv);
for v = 1:nv
    rows = find(var == variants(v));
    loc = captureRow(rows);
    assert(numel(unique(loc)) == numel(loc), 'M2:DuplicateResults', ...
        'Filas duplicadas para la misma captura en %s.', variants(v));
    rowIndex(loc,v) = rows;
end
present = rowIndex > 0;

summary = cell(0,8);
comparisons = cell(0,18);
detail = cell(2,1);
signals = ["RR","HR"];
estimateNames = ["RR_rpm","HR_bpm"];
for s = 1:2
    signal = signals(s);
    ref = asNumber(S.("REAL " + signal));
    refOK = isfinite(ref);
    refName = signal + "_real";
    if ismember(refName, string(A.Properties.VariableNames))
        embedded = asNumber(A.(refName));
        expected = ref(captureRow);
        check = isfinite(embedded) & isfinite(expected);
        assert(all(abs(embedded(check)-expected(check)) <= 1e-8), ...
            'M2:ReferenceMismatch', 'Las referencias de %s difieren entre M1 y Samples.', signal);
    end

    values = asNumber(A.(estimateNames(s)));
    estimate = nan(n,nv);
    estimate(present) = values(rowIndex(present));
    accepted = isfinite(estimate);
    stateName = "Estado_" + signal;
    state = strings(n,nv);
    state(~present) = "SIN_FILA_M1";
    if ismember(stateName, string(A.Properties.VariableNames))
        state(present) = string(A.(stateName)(rowIndex(present)));
        accepted = accepted & ismember(upper(strtrim(state)), ...
            ["ACEPTADA","ACEPTADO"]);
    end
    evaluable = accepted & refOK;
    commonAll = all(evaluable,2);
    err = estimate-ref;
    nRef = nnz(refOK);
    coverage = 100*sum(evaluable,1)/nRef;
    for v = 1:nv
        m = errorMetrics(err(evaluable(:,v),v));
        summary(end+1,:) = [{signal, variants(v), nRef, nnz(refOK & present(:,v)), ...
            nnz(evaluable(:,v)), coverage(v)}, num2cell(m(1:2))]; %#ok<AGROW>
        if v == 1, continue; end
        pair = evaluable(:,1) & evaluable(:,v);
        for scope = ["Base_y_variante", "Todas_las_variantes"]
            mask = pair;
            if scope == "Todas_las_variantes", mask = commonAll; end
            b = errorMetrics(err(mask,1));
            a = errorMetrics(err(mask,v));
            comparisons(end+1,:) = [{signal, baseName, variants(v), scope, ...
                nRef, nnz(mask), coverage(1), coverage(v), coverage(v)-coverage(1)}, ...
                num2cell([b,a,a(1:2)-b(1:2),a(3)-b(3)])]; %#ok<AGROW>
        end
    end
    comparable = evaluable(:,1) & evaluable;
    detail{s} = table(repelem(signal,n*nv,1), repmat(ids,nv,1), ...
        repelem(variants,n,1), repmat(ref,nv,1), estimate(:), state(:), ...
        present(:), evaluable(:), comparable(:), repmat(commonAll,nv,1), ...
        'VariableNames', {'Senal','Captura_ID','Variante','Referencia','Estimacion', ...
        'Estado_M1','Presente_en_M1','Aceptada_con_ref','Comun_con_base','Comun_todas'});
end

out.resumen = cell2table(summary, 'VariableNames', {'Senal','Variante','N_referencia', ...
    'N_filas_M1_con_ref','N_aceptadas_con_ref','Cobertura_pct','MAE','RMSE'});
out.comparacion = cell2table(comparisons, 'VariableNames', {'Senal','Base','Variante', ...
    'Subconjunto','N_referencia','N_comun','Cobertura_base_pct','Cobertura_variante_pct', ...
    'Delta_cobertura_pp','MAE_base','RMSE_base','Sesgo_base','MAE_variante', ...
    'RMSE_variante','Sesgo_variante','Delta_MAE','Delta_RMSE','Delta_sesgo'});
out.detalle = vertcat(detail{:});
out.workbook = outputFile;
writetable(out.comparacion, outputFile, 'Sheet','Comparacion_comun','WriteMode','overwritesheet');
writetable(out.resumen, outputFile, 'Sheet','Resumen','WriteMode','overwritesheet');
writetable(out.detalle, outputFile, 'Sheet','Detalle','WriteMode','overwritesheet');
end

function ids = captureIds(values)
ids = lower(strtrim(string(values)));
valid = ~ismissing(ids) & matches(ids, regexpPattern('^s?\d+_\d+(\.mat)?$'));
assert(all(valid), 'M2:InvalidCapture', 'Se esperaba un ID del tipo 1_1 o S1_1.mat.');
ids = regexprep(ids, '^s|\.mat$', '');
end

function x = asNumber(raw)
if isnumeric(raw), x = double(raw);
else, x = str2double(string(raw)); end
end

function m = errorMetrics(err)
m = [mean(abs(err)), sqrt(mean(err.^2)), mean(err)];
end
