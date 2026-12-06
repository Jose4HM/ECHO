function plot_figure3_iq_correction(info, output_dir)
% FIGURE 3 - FREQUENCY OFFSET COMPENSATION
% AND DYNAMIC I/Q CENTERING IN ECHO

required = {
    'phase_before_offset'
    'phase_after_offset'
    'iq_after_offset'
    'iq_dynamic_center'
    'iq_centered'
    'time_offset_s'
    'center_time_s'
};

for k = 1:numel(required)
    if ~isfield(info, required{k})
        error('Missing variable in info: %s', required{k});
    end
end

scriptDir = fileparts(mfilename('fullpath'));

if nargin < 2 || isempty(output_dir)
    output_dir = fullfile(scriptDir, 'paper_figures');
elseif isempty(regexp(output_dir, '^(?:[A-Za-z]:[\\/]|[\\/])', 'once'))
    output_dir = fullfile(scriptDir, output_dir);
end

if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end


% ---------------------------------------------------------
% DATA
% ---------------------------------------------------------

t = info.time_offset_s(:);

phi_before = info.phase_before_offset(:);
phi_after = info.phase_after_offset(:);

iq_offset = info.iq_after_offset(:);
center = info.iq_dynamic_center(:);
iq_corrected = info.iq_centered(:);

tc = info.center_time_s(:);

% Check dimensions
N = min([numel(t), numel(phi_before), ...
    numel(phi_after), numel(iq_offset)]);

t = t(1:N);
phi_before = phi_before(1:N);
phi_after = phi_after(1:N);
iq_offset = iq_offset(1:N);

N2 = min([numel(tc), numel(center), ...
    numel(iq_corrected)]);

tc = tc(1:N2);
center = center(1:N2);
iq_corrected = iq_corrected(1:N2);

% ---------------------------------------------------------
% FIGURES
% ---------------------------------------------------------

fig = figure( ...
    'Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 18 13]);

tl = tiledlayout(fig,2,2, ...
    'TileSpacing','compact', ...
    'Padding','compact');


% ---------------------------------------------------------
% (a) RELATIVE PHASE CHANGE AFTER FREQUENCY COMPENSATION
% ---------------------------------------------------------

ax1 = nexttile(tl);

% Align both phase signals at the initial sample
phase_difference = phi_before - phi_after;
phase_difference = phase_difference - phase_difference(1);

plot(t, phase_difference, ...
    'LineWidth', 1.2);

hold on;

yline(0, ':k', 'LineWidth', 1.2);

grid on;

xlabel('Time (s)');
ylabel('Relative phase difference (rad)');

title('(a) Phase difference due to frequency compensation');

legend('Relative phase change', 'Initial reference', ...
    'Location', 'best');

ylim([-2.5 0.15]);

% ---------------------------------------------------------
% (b) I/Q TRAJECTORY AND DYNAMIC CENTER
% ---------------------------------------------------------

ax2 = nexttile(tl);

plot(real(iq_offset),imag(iq_offset), ...
    '.', 'MarkerSize',4);

hold on;

% Dynamic center trajectory
plot(real(center),imag(center), ...
    '-o', ...
    'Color',[0.85 0.20 0.15], ...
    'LineWidth',1.5, ...
    'MarkerSize',4);

% Initial and final center positions
plot(real(center(1)),imag(center(1)), ...
    'gs','MarkerSize',7,'LineWidth',1.3);

plot(real(center(end)),imag(center(end)), ...
    'md','MarkerSize',7,'LineWidth',1.3);

axis equal;
grid on;

xlabel('In-phase (I)');
ylabel('Quadrature (Q)');

legend('I/Q trajectory', ...
       'Dynamic center trajectory', ...
       'Initial center', ...
       'Final center', ...
       'Location','best');

title('(b) I/Q trajectory and dynamic center');



% ---------------------------------------------------------
% (c) DYNAMIC CENTER ESTIMATION
% ---------------------------------------------------------

ax3 = nexttile(tl);

plot(tc,real(center), ...
    'LineWidth',1.2);

hold on;

plot(tc,imag(center), ...
    'LineWidth',1.2);

grid on;

xlabel('Time (s)');
ylabel('Center coordinate');

legend('Real center','Imaginary center', ...
       'Location','best');

title('(c) Time-varying I/Q center estimation');
% ---------------------------------------------------------
% Detect final segment with unchanged center
% ---------------------------------------------------------
dc = abs(diff(center));

tol = max(1e-10,1e-6*max(abs(center)));

last_change = find(dc > tol,1,'last');

if ~isempty(last_change)

    constant_start = last_change+1;

    if constant_start < numel(tc)

        xline(tc(constant_start),'--k', ...
            'Label','Start of held-center interval', ...
            'LabelVerticalAlignment','bottom', ...
            'FontSize',7, ...
            'HandleVisibility','off');

    end
end

% ---------------------------------------------------------
% (d) I/Q AFTER DYNAMIC CENTERING
% ---------------------------------------------------------

ax4 = nexttile(tl);

plot(real(iq_corrected),imag(iq_corrected), ...
    '.', 'MarkerSize',5);

hold on;

plot(0,0,'r+', ...
    'MarkerSize',11, ...
    'LineWidth',1.5);

axis equal;
grid on;

xlabel('In-phase (I)');
ylabel('Quadrature (Q)');

legend('Centered I/Q trajectory','Origin', ...
       'Location','best');

title('(d) I/Q trajectory after dynamic centering');
% ---------------------------------------------------------
% Common axis limits for I/Q comparison
% ---------------------------------------------------------
all_iq = [iq_offset(:); iq_corrected(:); center(:)];

lim = 1.05 * max(abs([real(all_iq); imag(all_iq)]));

set([ax2 ax4], ...
    'XLim', [-lim lim], ...
    'YLim', [-lim lim]);

axis(ax2,'square');
axis(ax4,'square');

set([ax1 ax2 ax3 ax4], ...
    'FontName','Arial', ...
    'FontSize',8, ...
    'LineWidth',0.8);

sgtitle(tl, ...
    sprintf('ECHO frequency compensation and dynamic I/Q centering | Estimated offset: %+.4f Hz', ...
    info.carrier_offset_hz), ...
    'FontWeight','bold', ...
    'FontSize',9);

% ---------------------------------------------------------
% EXPORT
% ---------------------------------------------------------

exportgraphics(fig, ...
    fullfile(output_dir,'Figure3_iq_correction.pdf'), ...
    'ContentType','vector');

exportgraphics(fig, ...
    fullfile(output_dir,'Figure3_iq_correction.png'), ...
    'Resolution',600);

savefig(fig, ...
    fullfile(output_dir,'Figure3_iq_correction.fig'));

fprintf('\nFigure 3 exported successfully.\n');

end
