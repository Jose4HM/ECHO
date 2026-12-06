function outputs = m3_rejection_analysis_ECHO(resultsFile, samplesFile, outputDir, makeFigures)
%M3_REJECTION_ANALYSIS_ECHO Evalua el mecanismo de rechazo de ECHO.
%
% outputs = m3_rejection_analysis_ECHO()
% outputs = m3_rejection_analysis_ECHO(resultsFile, samplesFile, outputDir)
% outputs = m3_rejection_analysis_ECHO(resultsFile, samplesFile, outputDir, false)
%
% Entradas por defecto (en la carpeta actual):
%   M1_results_ablation_ECHO.xlsx  Resultados exportados por M1.
%   ECHO_samples.xlsx           Referencias RR/HR (solo se usa para completar
%                               referencias ausentes en el archivo de M1).
%
% Salidas:
%   figures/Figure5_rejection_curves.pdf (publication figure, vector PDF)
%   rejection_analysis_ECHO.xlsx
%   figures/RR_MAE_vs_coverage.png
%   figures/HR_MAE_vs_coverage.png
%   figures/RR_error_distribution.png
%   figures/HR_error_distribution.png
%
% Metodologia:
%   - "Sin rechazo" usa todo candidato numerico disponible.
%   - "Con rechazo" usa el mismo candidato solo si ECHO lo acepto.
%   - Las curvas MAE-cobertura ordenan por UN indicador nativo cada vez. No
%     se construye un indice compuesto ni se modifican los umbrales de ECHO.
%
% La funcion no reprocesa senales ni modifica processing_vital_signs.m.

if nargin < 1 || isempty(resultsFile)
    resultsFile = fullfile(fileparts(mfilename('fullpath')), 'M1_results_ablation_ECHO.xlsx');
end
if nargin < 2 || isempty(samplesFile)
    samplesFile = fullfile(fileparts(resultsFile), 'ECHO_samples.xlsx');
end
if nargin < 3 || isempty(outputDir)
    outputDir = fileparts(resultsFile);
    if isempty(outputDir), outputDir = pwd; end
end
if nargin < 4 || isempty(makeFigures), makeFigures = true; end

assert(isfile(resultsFile), 'M3:MissingResults', ...
    'No se encontro el archivo de M1: %s', resultsFile);
if ~isfolder(outputDir), mkdir(outputDir); end
figureDir = fullfile(outputDir, 'figures');
if ~isfolder(figureDir), mkdir(figureDir); end

R = readtable(resultsFile, 'Sheet','Resultados', 'VariableNamingRule', 'preserve');
assert(height(R) > 0, 'M3:EmptyResults', ...
    'El archivo de resultados no contiene filas.');

% Columnas comunes. La busqueda tolera mayusculas, espacios y guiones.
variant = textColumn(R, {'Variante','Variant'}, "Base_ECHO");
fileId = textColumn(R, {'Archivo','File','Filename'}, "");
participant = textColumn(R, {'Participante','Participant','Subject','Sujeto'}, "");
sampleId = textColumn(R, {'Muestra','Sample','SampleID'}, "");

rrRef = numericColumn(R, {'RR_real','RR reference','RR_ref','RR true'});
hrRef = numericColumn(R, {'HR_real','HR reference','HR_ref','HR true'});
if (any(~isfinite(rrRef)) || any(~isfinite(hrRef))) && isfile(samplesFile)
    S = readtable(samplesFile, 'VariableNamingRule', 'preserve');
    [rrRef, hrRef] = completeReferences(R, S, rrRef, hrRef);
elseif ~isfile(samplesFile) && (any(~isfinite(rrRef)) || any(~isfinite(hrRef)))
    warning('M3:MissingSamples', ...
        ['No se encontro %s. Se analizaran unicamente las referencias ' ...
         'incluidas en los resultados de M1.'], samplesFile);
end

rrCandidate = numericColumn(R, {'rr_candidate_rpm','RR_candidate_rpm','RR candidato'});
hrCandidate = numericColumn(R, {'hr_candidate_bpm','HR_candidate_bpm','HR candidato'});
rrEstimate = numericColumn(R, {'RR_rpm','RR','RR estimada'});
hrEstimate = numericColumn(R, {'HR_bpm','HR','HR estimada'});
rrLow = logicalColumn(R, {'rr_low_confidence','RR_low_confidence'});
hrLow = logicalColumn(R, {'hr_low_confidence','HR_low_confidence'});
rrState = textColumn(R, {'Estado_RR','RR_state','RR status'}, "");
hrState = textColumn(R, {'Estado_HR','HR_state','HR status'}, "");

% Si una version anterior de M1 no exporto el candidato, la estimacion final
% es el mejor sustituto disponible. Los rechazados no pueden reconstruirse.
if all(~isfinite(rrCandidate)) && any(isfinite(rrEstimate))
    warning('M3:MissingRRCandidate', ...
        'Falta rr_candidate_rpm; se usara RR_rpm y no se recuperaran candidatos rechazados.');
    rrCandidate = rrEstimate;
end
if all(~isfinite(hrCandidate)) && any(isfinite(hrEstimate))
    warning('M3:MissingHRCandidate', ...
        'Falta hr_candidate_bpm; se usara HR_bpm y no se recuperaran candidatos rechazados.');
    hrCandidate = hrEstimate;
end

rrAccepted = acceptedMask(rrCandidate, rrEstimate, rrLow, rrState);
hrAccepted = acceptedMask(hrCandidate, hrEstimate, hrLow, hrState);

metricRows = [scenarioMetrics("RR", variant, rrRef, rrCandidate, rrAccepted); ...
              scenarioMetrics("HR", variant, hrRef, hrCandidate, hrAccepted)];
distributionRows = [distributionMetrics("RR", variant, rrRef, rrCandidate, rrAccepted); ...
                    distributionMetrics("HR", variant, hrRef, hrCandidate, hrAccepted)];

rrIndicators = indicatorDefinitions(R, "RR");
hrIndicators = indicatorDefinitions(R, "HR");
rrCurve = riskCoverageCurves("RR", variant, rrRef, rrCandidate, rrAccepted, rrIndicators);
hrCurve = riskCoverageCurves("HR", variant, hrRef, hrCandidate, hrAccepted, hrIndicators);
curveRows = [rrCurve; hrCurve];

rrRejected = rejectionDetail("RR", R, variant, fileId, participant, sampleId, ...
    rrRef, rrCandidate, rrAccepted, rrLow, rrState);
hrRejected = rejectionDetail("HR", R, variant, fileId, participant, sampleId, ...
    hrRef, hrCandidate, hrAccepted, hrLow, hrState);
rejectedRows = [rrRejected; hrRejected];

rejectionSummary = [rejectionCounts("RR", variant, rrRef, rrCandidate, rrAccepted); ...
                    rejectionCounts("HR", variant, hrRef, hrCandidate, hrAccepted)];

workbook = fullfile(outputDir, 'M3_rejection_analysis_ECHO.xlsx');
if isfile(workbook), delete(workbook); end
writetable(metricRows, workbook, 'Sheet', 'Metricas');
writetable(rejectionSummary, workbook, 'Sheet', 'Resumen_rechazo');
writetable(rejectedRows, workbook, 'Sheet', 'Candidatos_rechazados');
writetable(distributionRows, workbook, 'Sheet', 'Distribucion_error');
writetable(curveRows, workbook, 'Sheet', 'MAE_cobertura');
writetable(indicatorCatalog(rrIndicators, hrIndicators), workbook, 'Sheet', 'Indicadores_curvas');

if makeFigures
    plotPaperRejectionCurves(curveRows, metricRows, ...
        fullfile(figureDir, 'Figure5_rejection_curves.pdf'));
    plotRiskCoverage(rrCurve, "RR", fullfile(figureDir, 'RR_MAE_vs_coverage.png'));
    plotRiskCoverage(hrCurve, "HR", fullfile(figureDir, 'HR_MAE_vs_coverage.png'));
    plotErrorDistribution("RR", variant, rrRef, rrCandidate, rrAccepted, ...
        fullfile(figureDir, 'RR_error_distribution.png'));
    plotErrorDistribution("HR", variant, hrRef, hrCandidate, hrAccepted, ...
        fullfile(figureDir, 'HR_error_distribution.png'));
end

outputs = struct('workbook', workbook, 'figure_directory', figureDir, ...
    'metrics', metricRows, 'rejection_summary', rejectionSummary, ...
    'rejected_candidates', rejectedRows, 'risk_coverage', curveRows);

fprintf('\nM3 finalizado.\n  Libro: %s\n  Figuras: %s\n', workbook, figureDir);
end

function out = scenarioMetrics(signal, variant, ref, candidate, accepted)
variants = unique(variant, 'stable');
variants = ["Todas_las_variantes"; variants(:)];
rows = cell(0, 11);
for i = 1:numel(variants)
    if i == 1, group = true(size(variant)); else, group = variant == variants(i); end
    for scenario = ["Sin_rechazo", "Con_rechazo"]
        validRef = group & isfinite(ref);
        candidateMask = validRef & isfinite(candidate);
        if scenario == "Con_rechazo"
            used = candidateMask & accepted;
        else
            used = candidateMask;
        end
        e = candidate(used) - ref(used);
        rows(end+1,:) = {signal, variants(i), scenario, sum(group), sum(validRef), ...
            sum(candidateMask), sum(used), pct(sum(used), sum(validRef)), ...
            meanAbs(e), rootMeanSquare(e), safeMean(e)}; %#ok<AGROW>
    end
end
out = cell2table(rows, 'VariableNames', {'Senal','Variante','Escenario', ...
    'N_filas','N_referencia','N_candidatos','N_usados','Cobertura_pct', ...
    'MAE','RMSE','Bias'});
end

function out = rejectionCounts(signal, variant, ref, candidate, accepted)
variants = unique(variant, 'stable');
rows = cell(0, 9);
for i = 1:numel(variants)
    group = variant == variants(i);
    nRef = sum(group & isfinite(ref));
    nCand = sum(group & isfinite(ref) & isfinite(candidate));
    nAccept = sum(group & isfinite(ref) & isfinite(candidate) & accepted);
    nReject = nCand - nAccept;
    nNoCandidate = sum(group & isfinite(ref) & ~isfinite(candidate));
    rows(end+1,:) = {signal, variants(i), nRef, nCand, nAccept, nReject, ...
        pct(nReject,nCand), nNoCandidate, pct(nAccept,nRef)}; %#ok<AGROW>
end
out = cell2table(rows, 'VariableNames', {'Senal','Variante','N_referencia', ...
    'N_candidatos','N_aceptados','N_rechazados','Rechazo_pct', ...
    'N_sin_candidato','Cobertura_aceptada_pct'});
end

function out = distributionMetrics(signal, variant, ref, candidate, accepted)
variants = unique(variant, 'stable');
rows = cell(0, 10);
for i = 1:numel(variants)
    group = variant == variants(i) & isfinite(ref) & isfinite(candidate);
    for status = ["Aceptado", "Rechazado"]
        if status == "Aceptado", keep = group & accepted; else, keep = group & ~accepted; end
        ae = abs(candidate(keep) - ref(keep));
        q = safeQuantiles(ae);
        rows(end+1,:) = {signal, variants(i), status, numel(ae), ...
            safeMean(ae), q(1), q(2), q(3), safeMax(ae), safeStd(ae)}; %#ok<AGROW>
    end
end
out = cell2table(rows, 'VariableNames', {'Senal','Variante','Estado', ...
    'N','MAE','P25','Mediana','P75','Max','Desv_est'});
end

function out = rejectionDetail(signal, R, variant, fileId, participant, sampleId, ...
        ref, candidate, accepted, lowConfidence, state)
mask = isfinite(candidate) & ~accepted;
idx = find(mask);
reason = strings(numel(idx),1);
indicatorValues = strings(numel(idx),1);
for j = 1:numel(idx)
    k = idx(j);
    parts = strings(0,1);
    if lowConfidence(k), parts(end+1) = "low_confidence=true"; end %#ok<AGROW>
    if strlength(state(k)) > 0, parts(end+1) = "Estado=" + state(k); end %#ok<AGROW>
    if isempty(parts), parts = "Candidato no aceptado por ECHO"; end
    reason(j) = strjoin(parts, '; ');
    indicatorValues(j) = nativeIndicatorText(R, signal, idx(j));
end
out = table(repmat(signal,numel(idx),1), idx, variant(idx), fileId(idx), ...
    participant(idx), sampleId(idx), ref(idx), candidate(idx), ...
    abs(candidate(idx)-ref(idx)), lowConfidence(idx), state(idx), reason, indicatorValues, ...
    'VariableNames', {'Senal','Fila_M1','Variante','Archivo','Participante', ...
    'Muestra','Referencia','Candidato','Error_absoluto','Low_confidence', ...
    'Estado_original','Motivo_disponible','Indicadores_nativos'});
end

function txt = nativeIndicatorText(R, signal, row)
names = string(R.Properties.VariableNames);
prefix = normalizeNames(lower(signal) + "_");
take = startsWith(normalizeNames(names), prefix);
parts = strings(0,1);
for n = find(take)
    raw = R.(R.Properties.VariableNames{n});
    try
        value = string(raw(row,:));
        value = strjoin(value,"|");
        parts(end+1) = names(n) + "=" + value; %#ok<AGROW>
    catch
        % Ignora un tipo de columna que no tenga representacion textual.
    end
end
txt = strjoin(parts,'; ');
end

function defs = indicatorDefinitions(R, signal)
if signal == "RR"
    candidates = { ...
        'rr_prominence', true; 'rr_score_ratio', true; ...
        'rr_window_prominence', true; 'rr_window_agreement', true; ...
        'rr_amplitude_ratio', true; 'rr_consensus_prominence', true; ...
        'rr_signal_rms_rad', true};
else
    candidates = { ...
        'hr_prominence', true; 'hr_score_ratio', true; ...
        'hr_autocorr_peak', true; 'hr_folded_agreement', true; ...
        'hr_folded_spread', false; 'hr_signal_rms_rad', true; ...
        'hr_fusion_count', true; 'hr_agreement', true};
end
defs = struct('name', {}, 'values', {}, 'higherIsBetter', {});
for i = 1:size(candidates,1)
    [value, found, actual] = findNumericColumn(R, candidates(i,1));
    if found && any(isfinite(value))
        defs(end+1).name = string(actual); %#ok<AGROW>
        defs(end).values = value;
        defs(end).higherIsBetter = candidates{i,2};
    end
end
end

function out = riskCoverageCurves(signal, variant, ref, candidate, accepted, defs)
varNames = {'Senal','Variante','Indicador','Direccion','Punto','N_referencia', ...
    'N_indicador','N_usados','Cobertura_pct','MAE','RMSE','Bias'};
rows = cell(0, numel(varNames));
variants = unique(variant, 'stable');
for v = 1:numel(variants)
    group = variant == variants(v);
    nRef = sum(group & isfinite(ref));
    for d = 1:numel(defs)
        values = defs(d).values;
        valid = group & isfinite(ref) & isfinite(candidate) & isfinite(values);
        ids = find(valid);
        if isempty(ids), continue; end
        if defs(d).higherIsBetter, direction = "Mayor_es_mejor"; order = 'descend';
        else, direction = "Menor_es_mejor"; order = 'ascend'; end
        [~, o] = sort(values(ids), order, 'MissingPlacement', 'last');
        ids = ids(o);
        % Maximo 101 puntos por curva, conservando extremos.
        ks = unique(max(1, round(linspace(1, numel(ids), min(101,numel(ids))))));
        for k = ks
            use = ids(1:k);
            e = candidate(use)-ref(use);
            rows(end+1,:) = {signal, variants(v), defs(d).name, direction, ...
                "Barrido", nRef, numel(ids), k, pct(k,nRef), meanAbs(e), ...
                rootMeanSquare(e), safeMean(e)}; %#ok<AGROW>
        end
        native = ids(accepted(ids));
        e = candidate(native)-ref(native);
        rows(end+1,:) = {signal, variants(v), defs(d).name, direction, ...
            "Rechazo_original_ECHO", nRef, numel(ids), numel(native), ...
            pct(numel(native),nRef), meanAbs(e), rootMeanSquare(e), safeMean(e)}; %#ok<AGROW>
    end
end
out = cell2table(rows, 'VariableNames', varNames);
end

function out = indicatorCatalog(rrDefs, hrDefs)
rows = cell(0,3);
for signal = ["RR","HR"]
    if signal == "RR", defs = rrDefs; else, defs = hrDefs; end
    for i = 1:numel(defs)
        if defs(i).higherIsBetter, direction = "Mayor_es_mejor";
        else, direction = "Menor_es_mejor"; end
        rows(end+1,:) = {signal, defs(i).name, direction}; %#ok<AGROW>
    end
end
out = cell2table(rows, 'VariableNames', {'Senal','Indicador','Direccion'});
end

function plotPaperRejectionCurves(curves, metrics, filename)
if isempty(curves)
    warning('M3:MissingPaperCurve','Figure 5 requires MAE-coverage curves for Base_ECHO.');
    return
end
signals = ["RR", "HR"];
titles = ["(a) Respiratory rate", "(b) Heart rate"];
units = ["breaths/min", "bpm"];
indicators = ["rr_prominence", "rr_window_agreement"; ...
              "hr_prominence", "hr_autocorr_peak"];
labels = ["Spectral prominence", "Window agreement"; ...
          "Spectral prominence", "Autocorrelation peak"];
colors = [0.07 0.36 0.62; 0.78 0.31 0.13];
styles = {'-','--'};
ranking = curves.Variante == "Base_ECHO" & curves.Punto == "Barrido";
operating = metrics.Variante == "Base_ECHO" & metrics.Escenario == "Con_rechazo";

panels = cell(2,2);
points = cell(2,1);
for k = 1:numel(signals)
    points{k} = metrics(operating & metrics.Senal == signals(k),:);
    if height(points{k}) ~= 1 || ...
            ~all(isfinite([points{k}.Cobertura_pct, points{k}.MAE]))
        warning('M3:MissingPaperOperatingPoint', ...
            'Figure 5 requires a finite Base_ECHO rejection operating point for %s.', signals(k));
        return
    end
    for j = 1:size(indicators,2)
        keep = ranking & curves.Senal == signals(k) & curves.Indicador == indicators(k,j) & ...
            isfinite(curves.Cobertura_pct) & isfinite(curves.MAE);
        panels{k,j} = sortrows(curves(keep,:), 'Cobertura_pct');
        if height(panels{k,j}) < 2
            warning('M3:MissingPaperCurve', ...
                'Figure 5 requires at least two points for %s.', indicators(k,j));
            return
        end
    end
end

fig = figure('Visible','off','Color','w','Units','inches','Position',[1 1 7.1 5.6]);
cleanup = onCleanup(@() close(fig));
layout = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
for k = 1:numel(signals)
    ax = nexttile(layout);
    hold(ax,'on');
    for j = 1:size(indicators,2)
        t = panels{k,j};
        plot(ax,t.Cobertura_pct,t.MAE,'Color',colors(j,:), ...
            'LineStyle',styles{j},'LineWidth',1.6,'DisplayName',labels(k,j));
    end
    p = points{k};
    plot(ax,p.Cobertura_pct,p.MAE,'kd','MarkerFaceColor','k', ...
        'MarkerSize',6,'LineStyle','none','DisplayName','Original ECHO rejection');
    title(ax,titles(k),'FontWeight','bold');
    ylabel(ax,"MAE (" + units(k) + ")");
    xlim(ax,[0 100]);
    xticks(ax,0:20:100);
    ylim(ax,[0, ax.YLim(2)]);
    set(ax,'FontSize',10,'Box','off','TickDir','out','Layer','top', ...
        'XGrid','off','YGrid','on','GridAlpha',0.14);
    legend(ax,'Location','southoutside','Orientation','horizontal', ...
        'NumColumns',3,'Box','off','FontSize',9);
end
xlabel(layout,'Coverage (%)','FontSize',11);
exportgraphics(layout,filename,'ContentType','vector','BackgroundColor','white');
fprintf('Publication figure: %s\n',filename);
end

function plotRiskCoverage(T, signal, filename)
if isempty(T), warning('M3:NoCurves','No hay indicadores para las curvas de %s.',signal); return; end
fprintf('Generando figura MAE-cobertura %s...\n', signal);
f = figure('Visible','off','Color','w','Position',[100 100 1200 700]);
variants = unique(T.Variante, 'stable');
tl = tiledlayout(f, numel(variants), 1, 'TileSpacing','compact','Padding','compact');
for v = 1:numel(variants)
    ax = nexttile(tl); hold(ax,'on'); grid(ax,'on');
    Tv = T(T.Variante == variants(v) & T.Punto == "Barrido",:);
    indicators = unique(Tv.Indicador,'stable');
    colors = lines(max(1,numel(indicators)));
    for i = 1:numel(indicators)
        q = Tv(Tv.Indicador == indicators(i),:);
        plot(ax,q.Cobertura_pct,q.MAE,'LineWidth',1.5,'Color',colors(i,:), ...
            'DisplayName',strrep(indicators(i),'_','\_'));
    end
    native = T(T.Variante == variants(v) & T.Punto == "Rechazo_original_ECHO",:);
    if ~isempty(native)
        scatter(ax,median(native.Cobertura_pct,'omitnan'),median(native.MAE,'omitnan'), ...
            65,'k','d','filled','DisplayName','Original Rejection ECHO');
    end
    title(ax,strrep(variants(v),'_','\_')); xlabel(ax,'Coverage (%)'); ylabel(ax,'MAE');
    legend(ax,'Location','eastoutside');
end
title(tl, signal + ": MAE frente a cobertura por indicador nativo");
drawnow;
fprintf('  Exportando %s...\n', filename);
exportgraphics(f, filename, 'Resolution', 150); close(f);
end

function plotErrorDistribution(signal, variant, ref, candidate, accepted, filename)
valid = isfinite(ref) & isfinite(candidate);
if ~any(valid), warning('M3:NoErrors','No hay errores validos para %s.',signal); return; end
fprintf('Generando distribucion de error %s...\n', signal);
f = figure('Visible','off','Color','w','Position',[100 100 1200 650]);
ax = axes(f); hold(ax,'on'); grid(ax,'on');
variants = unique(variant,'stable');
colors = [0.20 0.55 0.85; 0.85 0.35 0.25];
labels = strings(0,1); x = 0;
for v = 1:numel(variants)
    for s = 1:2
        x = x + 1;
        if s == 1, keep = valid & variant==variants(v) & accepted; status="Aceptado";
        else, keep = valid & variant==variants(v) & ~accepted; status="Rechazado"; end
        y = abs(candidate(keep)-ref(keep));
        if ~isempty(y)
            jitter = linspace(-0.18,0.18,numel(y))';
            scatter(ax,x+jitter,y,20,colors(s,:),'filled','MarkerFaceAlpha',0.45);
            plot(ax,[x-0.25 x+0.25],[median(y) median(y)],'Color',colors(s,:), ...
                'LineWidth',3);
        end
        labels(end+1) = variants(v) + newline + status; %#ok<AGROW>
    end
end
set(ax,'XTick',1:numel(labels),'XTickLabel',labels,'TickLabelInterpreter','none');
ylabel(ax,'Error absoluto'); title(ax,signal + ": errores aceptados y rechazados");
drawnow;
exportgraphics(f,filename,'Resolution',150); close(f);
end

function accepted = acceptedMask(candidate, estimate, lowConfidence, state)
accepted = isfinite(candidate) & ~lowConfidence;
knownState = strlength(strtrim(state)) > 0;
if any(knownState)
    normState = normalizeNames(state);
    rejectWords = contains(normState,"rechaz") | contains(normState,"reject") | ...
        contains(normState,"sin candidato") | contains(normState,"no candidate") | ...
        contains(normState,"error");
    acceptWords = contains(normState,"acept") | contains(normState,"accept") | ...
        contains(normState,"ok");
    accepted(knownState & rejectWords) = false;
    accepted(knownState & acceptWords & isfinite(candidate)) = true;
end
% Una salida final numerica es evidencia de aceptacion en versiones de M1
% que no exportaban la bandera de confianza.
noDecision = ~knownState & ~lowConfidence;
accepted(noDecision & isfinite(estimate) & isfinite(candidate)) = true;
end

function [rrRef, hrRef] = completeReferences(R, S, rrRef, hrRef)
sRR = numericColumn(S, {'RR_real','RR reference','RR_ref','RR true','RR'});
sHR = numericColumn(S, {'HR_real','HR reference','HR_ref','HR true','HR'});
keys = {{'Archivo','File','Filename'}, {'Participante','Participant','Subject','Sujeto'}, ...
        {'Muestra','Sample','SampleID'}};
rKey = strings(height(R),1); sKey = strings(height(S),1); used = 0;
for i = 1:numel(keys)
    [rv, rf] = findTextColumn(R, keys{i});
    [sv, sf] = findTextColumn(S, keys{i});
    if rf && sf
        rKey = rKey + "|" + normalizeNames(rv);
        sKey = sKey + "|" + normalizeNames(sv);
        used = used + 1;
    end
end
if used == 0
    warning('M3:ReferenceJoin', ...
        'ECHO_samples.xlsx no comparte claves Archivo/Participante/Muestra con M1.');
    return
end
[tf, loc] = ismember(rKey, sKey);
fill = tf & ~isfinite(rrRef); rrRef(fill) = sRR(loc(fill));
fill = tf & ~isfinite(hrRef); hrRef(fill) = sHR(loc(fill));
end

function x = numericColumn(T, aliases)
[x, found] = findNumericColumn(T, aliases);
if ~found, x = nan(height(T),1); end
end

function [x, found, actual] = findNumericColumn(T, aliases)
[idx, found] = findColumn(T, aliases); actual = "";
if ~found, x = nan(height(T),1); return; end
actual = string(T.Properties.VariableNames{idx}); raw = T.(T.Properties.VariableNames{idx});
if isnumeric(raw) || islogical(raw), x = double(raw);
else, x = str2double(string(raw)); end
x = x(:);
end

function x = logicalColumn(T, aliases)
[idx, found] = findColumn(T, aliases);
if ~found, x = false(height(T),1); return; end
raw = T.(T.Properties.VariableNames{idx});
if islogical(raw), x = raw(:);
elseif isnumeric(raw), x = isfinite(raw(:)) & raw(:) ~= 0;
else
    s = normalizeNames(string(raw));
    x = s=="true" | s=="1" | s=="si" | s=="yes";
end
end

function x = textColumn(T, aliases, defaultValue)
[x, found] = findTextColumn(T, aliases);
if ~found, x = repmat(string(defaultValue),height(T),1); end
end

function [x, found] = findTextColumn(T, aliases)
[idx, found] = findColumn(T, aliases);
if ~found, x = strings(height(T),1); return; end
x = string(T.(T.Properties.VariableNames{idx})); x = x(:);
end

function [idx, found] = findColumn(T, aliases)
names = normalizeNames(string(T.Properties.VariableNames));
aliases = normalizeNames(string(aliases));
idx = find(ismember(names,aliases),1); found = ~isempty(idx);
end

function s = normalizeNames(s)
s = lower(strtrim(string(s)));
s = replace(s,{'_','-','.',char(160)},' ');
s = regexprep(s,'\s+',' ');
end

function value = pct(a,b)
if b > 0, value = 100*a/b; else, value = NaN; end
end
function value = meanAbs(x)
if isempty(x), value=NaN; else, value=mean(abs(x),'omitnan'); end
end
function value = rootMeanSquare(x)
if isempty(x), value=NaN; else, value=sqrt(mean(x.^2,'omitnan')); end
end
function value = safeMean(x)
if isempty(x), value=NaN; else, value=mean(x,'omitnan'); end
end
function value = safeStd(x)
if numel(x)<2, value=NaN; else, value=std(x,'omitnan'); end
end
function value = safeMax(x)
if isempty(x), value=NaN; else, value=max(x,[],'omitnan'); end
end
function q = safeQuantiles(x)
if isempty(x), q=[NaN NaN NaN]; else, q=prctile(x,[25 50 75]); end
end
