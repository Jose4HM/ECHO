function plot_figure5_validation( ...
    rpmA,bpmA,infoA,rpmB,bpmB,infoB,output_dir)
% ---------------------------------------------------------
% FIGURE 5 - CONFIDENCE-BASED VALIDATION AND REJECTION
% ---------------------------------------------------------
if nargin < 7 || isempty(output_dir)
    output_dir = fullfile(fileparts(mfilename('fullpath')), 'paper_figures');
elseif isempty(regexp(output_dir, '^(?:[A-Za-z]:[\\/]|[\\/])', 'once'))
    output_dir = fullfile(fileparts(mfilename('fullpath')), output_dir);
end

if ~exist(output_dir,'dir')
    mkdir(output_dir);
end
% ---------------------------------------------------------
% Validate selected examples
% ---------------------------------------------------------
assert(isfinite(bpmA), ...
    'Recording A must have an accepted HR estimate.');

assert(isnan(bpmB) && infoB.hr_low_confidence && ...
    isfinite(infoB.hr_candidate_bpm), ...
    'Recording B must have a rejected HR candidate.');

% ---------------------------------------------------------
% VALIDATION CRITERIA
% ---------------------------------------------------------

thresholds = [3; 0.010; 0.20; 1.40; 2];

valuesA = get_hr_metrics(infoA);
valuesB = get_hr_metrics(infoB);

ratioA = valuesA ./ thresholds;
ratioB = valuesB ./ thresholds;

labels = {
    'HR windows (3)'
    'Phase RMS (0.010 rad)'
    'Autocorrelation peak (0.20)'
    'Spectral prominence (1.40)'
    'Estimator consensus (2)'
};

common_max = 3.6;

% ---------------------------------------------------------
% FIGURE
% ---------------------------------------------------------

fig = figure( ...
    'Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 22 15]);

tl = tiledlayout(fig,2,2, ...
    'TileSpacing','compact', ...
    'Padding','compact');

% ---------------------------------------------------------
% (a) ACCEPTED HR SPECTRUM
% ---------------------------------------------------------

ax1 = nexttile(tl);

plot_hr_spectrum(ax1,infoA,bpmA,true);

title(ax1,'(a) Accepted HR estimate');

% ---------------------------------------------------------
% (b) REJECTED HR SPECTRUM
% ---------------------------------------------------------

ax2 = nexttile(tl);

plot_hr_spectrum(ax2,infoB, ...
    infoB.hr_candidate_bpm,false);

title(ax2,'(b) Rejected HR candidate');

% ---------------------------------------------------------
% (c) ACCEPTED VALIDATION CRITERIA
% ---------------------------------------------------------

ax3 = nexttile(tl);

plot_validation(ax3,valuesA,ratioA, ...
    labels,common_max);

title(ax3,sprintf( ...
    '(c) Accepted | HR = %.1f bpm',bpmA));

% ---------------------------------------------------------
% (d) REJECTED VALIDATION CRITERIA
% ---------------------------------------------------------

ax4 = nexttile(tl);

plot_validation(ax4,valuesB,ratioB, ...
    labels,common_max);

title(ax4,'(d) Rejected | HR = NaN');

% ---------------------------------------------------------
% FORMATTING
% ---------------------------------------------------------

set([ax1 ax2 ax3 ax4], ...
    'FontName','Arial', ...
    'FontSize',8, ...
    'LineWidth',0.8);

sgtitle(tl,sprintf( ...
    ['ECHO confidence-based HR validation | ' ...
    'RR(A): %.1f | RR(B): %.1f breaths/min'], ...
    rpmA,rpmB), ...
    'FontSize',10, ...
    'FontWeight','bold');

% ---------------------------------------------------------
% EXPORT
% ---------------------------------------------------------

exportgraphics(fig, ...
    fullfile(output_dir,'Figure5_validation.pdf'), ...
    'ContentType','vector');

exportgraphics(fig, ...
    fullfile(output_dir,'Figure5_validation.png'), ...
    'Resolution',600);

savefig(fig, ...
    fullfile(output_dir,'Figure5_validation.fig'));

fprintf('\nFigure 5 exported successfully.\n');

end

% =========================================================
% AUXILIARY FUNCTION: HR METRICS
% =========================================================

function values = get_hr_metrics(info)

values = [
    numel(info.hr_window_bpm)
    info.hr_signal_rms_rad
    info.hr_autocorr_peak
    info.hr_prominence
    info.hr_fusion_count
];

end

% =========================================================
% AUXILIARY FUNCTION: HR SPECTRUM
% =========================================================

function plot_hr_spectrum(ax,info,candidate,accepted)

f = info.f_hr_axis(:);
P = info.P_hr(:);

Pdb = 20*log10(max(P/max(max(P),eps),eps));

plot(ax,f,Pdb, ...
    'LineWidth',1.1, ...
    'DisplayName','Magnitude spectrum');

hold(ax,'on');
grid(ax,'on');

% HR search range
xline(ax,55/60,':k','HandleVisibility','off');
xline(ax,160/60,':k','HandleVisibility','off');

if accepted

    color_line = [0.10 0.55 0.25];

    label = sprintf('Accepted HR: %.1f bpm', ...
        candidate);

else

    color_line = [0.85 0.20 0.15];

    label = sprintf('Rejected candidate: %.1f bpm', ...
        candidate);

end

xline(ax,candidate/60,'--', ...
    'Color',color_line, ...
    'LineWidth',1.5, ...
    'DisplayName',label);

xlabel(ax,'Frequency (Hz)');
ylabel(ax,'Normalized magnitude (dB)');

xlim(ax,[0.5 3.5]);
ylim(ax,[-60 5]);

legend(ax,'Location','northeast','FontSize',8);

end

% =========================================================
% AUXILIARY FUNCTION: VALIDATION CRITERIA
% =========================================================

function plot_validation(ax,values,ratios,labels,xmax)

% Display limit for large normalized values
display_cap = 2.4;
display_ratios = min(ratios,display_cap);
display_ratios(~isfinite(ratios)) = NaN;

h = barh(ax,1:5,display_ratios,0.60);
h.FaceColor = 'flat';

for j = 1:5

    if ~isfinite(ratios(j))

        h.CData(j,:) = [0.6 0.6 0.6];

    elseif ratios(j) >= 1

        h.CData(j,:) = [0.20 0.60 0.35];

    else

        h.CData(j,:) = [0.85 0.25 0.20];

    end

end

hold(ax,'on');

% Acceptance threshold
xline(ax,1,'--k', ...
    'LineWidth',1.2, ...
    'HandleVisibility','off');

yticks(ax,1:5);
yticklabels(ax,labels);

set(ax,'YDir','reverse');

xlim(ax,[-0.10 xmax]);

xlabel(ax,'Measured value / acceptance threshold');

grid(ax,'on');

% Display measured values and failed criteria
for j = 1:5

    if ~isfinite(ratios(j))

        text(ax,0.08,j,'N/A', ...
            'FontSize',8);

        continue;

    end

    if ratios(j) < 1

        plot(ax,display_ratios(j),j,'rx', ...
            'MarkerSize',9, ...
            'LineWidth',1.8, ...
            'HandleVisibility','off');

    end

    if ratios(j) > display_cap

        % Explicitly identify truncated bars
        plot(ax,display_cap,j,'k>', ...
            'MarkerFaceColor','k', ...
            'MarkerSize',5);

        label = sprintf('%.3g (%.1fx)', ...
            values(j),ratios(j));

    else

        label = sprintf('%.3g',values(j));

    end

    text(ax,display_ratios(j)+0.10,j,label, ...
        'FontSize',8, ...
        'VerticalAlignment','middle');

end

end
