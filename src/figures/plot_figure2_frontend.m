
function plot_figura2_frontend(rx, cfg, iq, Fs, front_info, output_dir)
% FIGURE 2 - ECHO DIGITAL FRONT-END PROCESSING
% Publication-quality visualization using actual experimental data.

rx = rx(:);
iq = iq(:);

if isempty(rx) || isempty(iq)
    error('Raw or baseband I/Q data are empty.');
end

if any(~isfinite(rx))
    good = isfinite(rx);
    if nnz(good) < 2
        error('Insufficient finite raw I/Q samples.');
    end
    idx = (1:numel(rx)).';
    rx = interp1(idx(good), rx(good), idx, 'linear', 'extrap');
end

if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end

f_nom = front_info.nominal_hz;
f_meas = front_info.measured_hz;

if ~isfinite(f_meas)
    f_meas = f_nom;
end

% ---------------------------------------------------------
% FIGURE CONFIGURATION
% ---------------------------------------------------------

fig = figure( ...
    'Color', 'w', ...
    'Units', 'centimeters', ...
    'Position', [2 2 18 13]);

tl = tiledlayout(fig, 2, 2, ...
    'TileSpacing', 'compact', ...
    'Padding', 'compact');

% ---------------------------------------------------------
% (a) RAW RX LOW-IF SPECTRUM
% ---------------------------------------------------------

ax1 = nexttile(tl);

Nraw = min(numel(rx), 2^20);

i0 = floor((numel(rx)-Nraw)/2)+1;
xraw = rx(i0:i0+Nraw-1);

% DC removal, consistent with frontend_dsp
xraw = xraw - mean(xraw);

Nfft = 2^nextpow2(Nraw);
w = hamming(Nraw, 'periodic');

X = fftshift(fft(xraw.*w, Nfft));

f = (-Nfft/2:Nfft/2-1) * cfg.fs/Nfft;

mag = 20*log10(abs(X)/max(abs(X)) + eps);


hSpec = plot(f/1e3, mag, 'LineWidth', 0.9);
hold on;

df = cfg.fs/Nfft;

if abs(f_meas-f_nom) <= 2*df

    hTone = xline(f_nom/1e3, '--r', ...
        'LineWidth', 1.2);

    legend([hSpec hTone], ...
        {'Received spectrum','Nominal / measured'}, ...
        'Location','best');

else

    hNom = xline(f_nom/1e3, ':k', ...
        'LineWidth', 1.1);

    hMeas = xline(f_meas/1e3, '--r', ...
        'LineWidth', 1.1);

    legend([hSpec hNom hMeas], ...
        {'Received spectrum','Nominal','Measured'}, ...
        'Location','best');
end

half_span = max(8e3, abs(f_meas-f_nom)+2e3);

xlim([min(f_nom,f_meas)-half_span, ...
      max(f_nom,f_meas)+half_span]/1e3);

text(ax1,0.02,0.95, ...
    sprintf('Offset: %+.2f Hz',front_info.offset_hz), ...
    'Units','normalized', ...
    'VerticalAlignment','top', ...
    'FontSize',8, ...
    'BackgroundColor','w', ...
    'Margin',2);

grid on;
xlabel('Frequency (kHz)');
ylabel('Normalized magnitude (dB)');
title('(a) Received low-IF spectrum');


% ---------------------------------------------------------
% (b) FINAL BASEBAND SPECTRUM
% ---------------------------------------------------------

ax2 = nexttile(tl);

Nb = numel(iq);

% DC removal is used only for spectral visualization.
xbb = iq - mean(iq);

Nfft_bb = 2^nextpow2(Nb);

Xbb = fftshift(fft( ...
    xbb.*hamming(Nb, 'periodic'), Nfft_bb));

fbb = (-Nfft_bb/2:Nfft_bb/2-1) * Fs/Nfft_bb;

mag_bb = 20*log10(abs(Xbb)/max(abs(Xbb)) + eps);

plot(fbb, mag_bb, 'LineWidth', 0.9);

xlim([-3.5 3.5]);

grid on;
xlabel('Frequency (Hz)');
ylabel('Normalized magnitude (dB)');
title('(b) Downconverted baseband spectrum');

% ---------------------------------------------------------
% (c) BASEBAND I/Q TIME SERIES
% ---------------------------------------------------------

ax3 = nexttile(tl);

duration_show = 10;

start_show_s = min(5, max(0, Nb/Fs-duration_show));

i_start = floor(start_show_s*Fs)+1;

i_end = min(Nb, ...
    i_start + round(duration_show*Fs)-1);

idx_show = i_start:i_end;

t = (idx_show-1)'/Fs;

plot(t, real(iq(idx_show)), 'LineWidth', 0.9);
hold on;

plot(t, imag(iq(idx_show)), 'LineWidth', 0.9);

grid on;
xlabel('Time (s)');
ylabel('Amplitude');

legend('I', 'Q', 'Location', 'best');

title('(c) Baseband I/Q signals');

% ---------------------------------------------------------
% (d) BASEBAND I/Q CONSTELLATION
% ---------------------------------------------------------

ax4 = nexttile(tl);

idx = unique(round(linspace( ...
    1, Nb, min(5000,Nb))));

plot(real(iq(idx)), imag(iq(idx)), '.', ...
    'MarkerSize', 5);
hold on;

% Global Kasa circle fitting (diagnostic only)
I = real(iq(idx));
Q = imag(iq(idx));

A = [I(:), Q(:), ones(numel(I),1)];
b = -(I(:).^2 + Q(:).^2);

p = A\b;

Ic = -p(1)/2;
Qc = -p(2)/2;

fprintf('Estimated global I/Q center: I = %.4f, Q = %.4f\n', Ic, Qc);

plot(Ic, Qc, 'mx', ...
    'MarkerSize', 12, ...
    'LineWidth', 2);

plot(0, 0, 'r+', ...
    'MarkerSize', 9, ...
    'LineWidth', 1.2);

axis equal;
grid on;

xlabel('In-phase (I)');
ylabel('Quadrature (Q)');

title('(d) Uncorrected baseband I/Q trajectory');

% ---------------------------------------------------------
% GENERAL FORMATTING
% ---------------------------------------------------------

set([ax1 ax2 ax3 ax4], ...
    'FontName', 'Arial', ...
    'FontSize', 8, ...
    'LineWidth', 0.8);

sgtitle(tl, sprintf( ...
    'ECHO digital front-end processing| Low-IF: %.2f kHz | Output sampling rate: %.0f Hz', ...
    f_meas/1e3, Fs), ...
    'FontWeight', 'bold', ...
    'FontSize', 10);

% ---------------------------------------------------------
% EXPORT PUBLICATION FIGURES
% ---------------------------------------------------------

pdf_file = fullfile(output_dir, ...
    'Figure2_frontend.pdf');

png_file = fullfile(output_dir, ...
    'Figure2_frontend.png');

fig_file = fullfile(output_dir, ...
    'Figure2_frontend.fig');

exportgraphics(fig, pdf_file, ...
    'ContentType', 'vector');

exportgraphics(fig, png_file, ...
    'Resolution', 600);

savefig(fig, fig_file);

fprintf('\nFigure 2 exported successfully:\n');
fprintf('%s\n', pdf_file);
fprintf('%s\n', png_file);
fprintf('%s\n', fig_file);

end
