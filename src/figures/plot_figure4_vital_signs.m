
function plot_figura4_vital_signs(rpm,bpm,info,output_dir)
% FIGURE 4 - RESPIRATORY AND CARDIAC SIGNAL EXTRACTION

if nargin < 4 || isempty(output_dir)
    output_dir = fullfile(pwd,'paper_figures');
end

if ~exist(output_dir,'dir')
    mkdir(output_dir);
end

% ---------------------------------------------------------
% DATA
% ---------------------------------------------------------

Fs = info.Fs;

phi = info.x(:);
x_rr = info.x_rr(:);
x_hr = info.x_hr(:);

f_rr = info.f_rr_axis(:);
P_rr = info.P_rr(:);

f_hr = info.f_hr_axis(:);
P_hr = info.P_hr(:);

t = (0:numel(phi)-1)'/Fs;
t_rr = (0:numel(x_rr)-1)'/Fs;
t_hr = (0:numel(x_hr)-1)'/Fs;

% Normalize magnitude spectra for visualization
P_rr_db = 20*log10(max(P_rr/max(max(P_rr),eps),eps));
P_hr_db = 20*log10(max(P_hr/max(max(P_hr),eps),eps));

% ---------------------------------------------------------
% FIGURE
% ---------------------------------------------------------

fig = figure( ...
    'Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 22 16]);

tl = tiledlayout(fig,3,2, ...
    'TileSpacing','compact', ...
    'Padding','compact');

% ---------------------------------------------------------
% (a) PROCESSED PHASE SIGNAL
% ---------------------------------------------------------

ax1 = nexttile(tl,[1 2]);

plot(t,phi,'LineWidth',1);

grid on;

xlabel('Processed time (s)');
ylabel('Phase (rad)');

title('(a) Detrended and high-pass filtered phase');

xlim([0 t(end)]);

% ---------------------------------------------------------
% (b) RESPIRATORY SIGNAL
% ---------------------------------------------------------

ax2 = nexttile(tl);

plot(t_rr,x_rr,'LineWidth',1);

grid on;

xlabel('Processed time (s)');
ylabel('Phase (rad)');

title('(b) Filtered respiratory signal');

xlim([0 t_rr(end)]);

% ---------------------------------------------------------
% (c) RESPIRATORY SPECTRUM
% ---------------------------------------------------------

ax3 = nexttile(tl);

plot(f_rr,P_rr_db,'LineWidth',1.1, ...
    'DisplayName','Magnitude spectrum');

hold on;
grid on;

% Respiratory search limits
xline(6/60,':k','HandleVisibility','off');
xline(45/60,':k','HandleVisibility','off');

% Accepted respiratory estimate
if isfinite(rpm)
    xline(rpm/60,'--r', ...
        'LineWidth',1.2, ...
        'DisplayName',sprintf('RR = %.1f breaths/min',rpm));
end

legend('Location','northeast','FontSize',8);

xlabel('Frequency (Hz)');
ylabel('Normalized magnitude (dB)');

title('(c) Respiratory spectrum');

xlim(ax3,[0 1.2]);
ylim([-60 5]);

% ---------------------------------------------------------
% (d) CARDIAC SIGNAL
% ---------------------------------------------------------

ax4 = nexttile(tl);

plot(t_hr,x_hr,'LineWidth',1);

grid on;

xlabel('Processed time (s)');
ylabel('Phase (rad)');

title('(d) Filtered cardiac signal');

% Display a shorter interval for visual clarity
if t_hr(end) >= 20
    xlim([10 20]);
else
    xlim([0 t_hr(end)]);
end

% ---------------------------------------------------------
% (e) CARDIAC SPECTRUM
% ---------------------------------------------------------


ax5 = nexttile(tl);

plot(f_hr,P_hr_db,'LineWidth',1.1, ...
    'DisplayName','Magnitude spectrum');

hold on;
grid on;

% Cardiac search limits
xline(55/60,':k','HandleVisibility','off');
xline(160/60,':k','HandleVisibility','off');

% Respiratory harmonic references
if isfinite(rpm) && rpm > 0

    f_resp = rpm/60;

    k_min = max(2,ceil((55/60)/f_resp));
    k_max = floor((160/60)/f_resp);

    for k = k_min:k_max

        fh = k*f_resp;

        xline(fh,':', ...
            'Color',[0.7 0.7 0.7], ...
            'HandleVisibility','off');

    end

end

% Accepted cardiac estimate
if isfinite(bpm)
    xline(bpm/60,'--r', ...
        'LineWidth',1.2, ...
        'DisplayName',sprintf('HR = %.1f bpm',bpm));
end

legend('Location','northeast','FontSize',8);

xlabel('Frequency (Hz)');
ylabel('Normalized magnitude (dB)');

title('(e) Median-aggregated cardiac spectrum');

xlim([0.5 3.5]);
ylim([-60 5]);


% ---------------------------------------------------------
% FORMATTING
% ---------------------------------------------------------

set([ax1 ax2 ax3 ax4 ax5], ...
    'FontName','Arial', ...
    'FontSize',8, ...
    'LineWidth',0.8);

sgtitle(tl, ...
    sprintf(['ECHO physiological signal extraction | ' ...
    'RR: %.1f breaths/min | HR: %.1f bpm'],rpm,bpm), ...
    'FontSize',10, ...
    'FontWeight','bold');

% ---------------------------------------------------------
% EXPORT
% ---------------------------------------------------------

exportgraphics(fig, ...
    fullfile(output_dir,'Figure4_vital_signs.pdf'), ...
    'ContentType','vector');

exportgraphics(fig, ...
    fullfile(output_dir,'Figure4_vital_signs.png'), ...
    'Resolution',600);

savefig(fig, ...
    fullfile(output_dir,'Figure4_vital_signs.fig'));

fprintf('\nFigure 4 exported successfully.\n');

end
