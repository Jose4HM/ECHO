function R = validate_with_synthetic(n_rep)
% =========================================================================
% ECHO - Experimental Continuous-Wave Human Observation
% Copyright (C) 2026 Jose A. Hancco Mamani
% SPDX-License-Identifier: GPL-3.0-only
%
% This program is free software: you can redistribute it
% and/or modify it under the terms of the GNU General
% Public License as published by the Free Software Foundation,
% version 3 of the License.
% =========================================================================

% VALIDATE_WITH_SYNTHETIC Accuracy of the RR/HR estimators against a known
% ground truth, using synthetic I/Q signals.
%
% Syntax:
%   R = validate_with_synthetic(n_rep)
%
% Description:
%   For each test condition (noise level, residual frequency offset, I/Q
%   center offset and drift), generate n_rep synthetic recordings with
%   generate_synthetic_iq.m, process them with processing_vital_signs.m, and
%   compare the estimates with the exact RR and HR. The same n_rep truths
%   and random seeds are used in every condition, so the conditions can be
%   compared directly.
%
% Input:
%   n_rep - Number of recordings per condition (default 20).
%
% Output:
%   R - Structure array, one element per condition, with fields:
%       Condition, CoverageRR, CoverageHR (fraction of valid estimates),
%       MAE_RR (breaths/min), MAE_HR (bpm) over the valid estimates, and
%       GrossHR (number of accepted HR estimates with error > 10 bpm).
%
% Notes:
%   The synthetic signals are generated directly at the 100 Hz baseband
%   rate, so the digital front-end is not exercised here. To test it, use
%   generate_synthetic_iq(...,'Mode','lowif','OutFile',...) and replotear.m.

if nargin < 1 || isempty(n_rep)
    n_rep = 20;
end
Fs = 100;

% Physiological filters, as designed in replotear.m.
dHP = designfilt('highpassiir', 'FilterOrder',4, ...
    'HalfPowerFrequency',0.04, 'SampleRate',Fs);
dLP = designfilt('lowpassiir', 'FilterOrder',4, ...
    'HalfPowerFrequency',0.8, 'SampleRate',Fs);

% Test conditions: {label, name-value arguments for generate_synthetic_iq}.
cond = { ...
    'Reference (SNR 30 dB)',     {}; ...
    'SNR 20 dB',                 {'SNR_dB',20}; ...
    'SNR 10 dB',                 {'SNR_dB',10}; ...
    'SNR 0 dB',                  {'SNR_dB',0}; ...
    'Frequency offset 0.05 Hz',  {'FreqOffset',0.05}; ...
    'I/Q center drift',          {'CenterDrift',0.3-0.1j}; ...
    'Large I/Q center offset',   {'CenterOffset',0.5-0.4j}};

% The same ground truths in every condition (ranges of the dataset).
rr_true = linspace(10, 25, n_rep).';
hr_true = linspace(60, 90, n_rep).';
hr_true = hr_true(randperm(n_rep));      % decouple RR and HR

nc = size(cond,1);
R = struct('Condition',{},'CoverageRR',{},'CoverageHR',{}, ...
    'MAE_RR',{},'MAE_HR',{},'GrossHR',{});

for c = 1:nc
    rr_est = nan(n_rep,1);
    hr_est = nan(n_rep,1);
    for r = 1:n_rep
        iq = generate_synthetic_iq('RR',rr_true(r), 'HR',hr_true(r), ...
            'Seed',r, cond{c,2}{:});
        rpm = NaN;  bpm = NaN;
        evalc('[rpm, bpm] = processing_vital_signs(iq, Fs, dHP, dLP);');
        rr_est(r) = rpm;
        hr_est(r) = bpm;
    end
    okr = isfinite(rr_est);
    okh = isfinite(hr_est);
    R(c).Condition  = cond{c,1};
    R(c).CoverageRR = mean(okr);
    R(c).CoverageHR = mean(okh);
    R(c).MAE_RR     = mean(abs(rr_est(okr) - rr_true(okr)));
    R(c).MAE_HR     = mean(abs(hr_est(okh) - hr_true(okh)));
    R(c).GrossHR    = sum(abs(hr_est(okh) - hr_true(okh)) > 10);
end

fprintf('\n%-28s %8s %8s %9s %9s %8s\n', 'Condition', 'Cov. RR', ...
    'Cov. HR', 'MAE RR', 'MAE HR', 'HR>10');
for c = 1:nc
    fprintf('%-28s %7.0f%% %7.0f%% %9.2f %9.2f %8d\n', R(c).Condition, ...
        100*R(c).CoverageRR, 100*R(c).CoverageHR, R(c).MAE_RR, ...
        R(c).MAE_HR, R(c).GrossHR);
end
fprintf('(MAE over the valid estimates; RR in breaths/min, HR in bpm; n = %d per condition)\n', n_rep);
end
