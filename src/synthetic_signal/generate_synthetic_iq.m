function [iq, cfg, truth] = generate_synthetic_iq(varargin)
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

% GENERATE_SYNTHETIC_IQ Synthetic CW-radar I/Q signal with known RR and HR.
%
% Syntax:
%   [iq, cfg, truth] = generate_synthetic_iq('RR',16,'HR',72,'SNR_dB',25)
%
% Description:
%   Generates the complex signal that a CW radar would receive from a
%   resting subject, with known respiratory rate (RR) and heart rate (HR).
%   Because the ground truth is exact, the output can be used to validate
%   the processing pipeline, to study its failure conditions, and for
%   teaching, without any SDR hardware.
%
%   Signal model (complex baseband):
%     x(t) = [ c(t) + A*exp(j*phi(t)) ] * exp(j*2*pi*df*t) + n(t)
%     phi(t) = phi0 + (4*pi/lambda) * ( x_resp(t) + x_heart(t) )
%   where c(t) is the I/Q center (static clutter and direct coupling), A is
%   the radius of the I/Q arc, df is the residual carrier frequency offset,
%   lambda is the carrier wavelength, and n(t) is white complex Gaussian
%   noise. The chest displacement is x_resp(t) (sinusoid plus a second
%   harmonic) and x_heart(t) (sinusoid).
%
% Name-value inputs (defaults in parentheses):
%   'RR'           - Respiratory rate, breaths/min (15).
%   'HR'           - Heart rate, beats/min (70).
%   'Duration'     - Recording duration, s (60).
%   'SNR_dB'       - Signal-to-noise ratio referred to the 100 Hz baseband
%                    output, relative to the arc amplitude A (30). Inf = no noise.
%   'FreqOffset'   - Residual Tx-Rx carrier frequency offset, Hz (0).
%   'CenterOffset' - Complex I/Q center c(0), same units as 'Amplitude'
%                    (-0.20+0.15j).
%   'CenterDrift'  - Complex change of the center over the recording; a
%                    non-zero value exercises the dynamic I/Q centering (0).
%   'Amplitude'    - Radius A of the I/Q arc (0.45).
%   'RespAmp_mm'   - Peak chest displacement due to respiration, mm (4).
%   'HeartAmp_mm'  - Peak chest displacement due to the heartbeat, mm (0.3).
%   'RespHarmonic' - Amplitude of the 2nd respiratory harmonic relative to
%                    the fundamental (0.2).
%   'Carrier_Hz'   - Carrier frequency, Hz (5.94e9).
%   'Mode'         - 'baseband' (default): complex baseband at Fs_out, to be
%                    passed to processing_vital_signs.m (fast, light).
%                    'lowif': raw low-IF samples at Fs_raw, with the
%                    format expected by frontend_dsp.m and replotear.m.
%   'Fs_out'       - Baseband sampling rate, Hz (100).
%   'Fs_raw'       - Raw sampling rate in 'lowif' mode, Hz (1e6).
%   'LowIF_Hz'     - Low-IF tone frequency in 'lowif' mode, Hz (1e5).
%   'Seed'         - Seed of the random generator, for reproducibility ([]).
%   'OutFile'      - If not empty, the result is saved to this .mat file. In
%                    'lowif' mode the file contains rx_continuous, cfg and
%                    truth and can be read by replotear.m. In 'baseband'
%                    mode it contains iq, cfg and truth.
%
% Outputs:
%   iq    - Complex column vector (baseband at Fs_out, or raw low-IF).
%   cfg   - Structure with fs and tx_tone_hz (same fields as real recordings).
%   truth - Structure with the parameters used (RR_bpm, HR_bpm, etc.).
%
% Notes:
%   - A 60 s recording in 'lowif' mode at 1 MS/s has 6e7 complex samples
%     (about 960 MB in double precision) and takes a minute or two to build.
%   - The noise is white. Its level is set so that, after ideal decimation
%     to Fs_out, its variance equals A^2 / 10^(SNR_dB/10).
%   - Not modeled: body motion, I/Q gain and phase imbalance, clutter from
%     moving objects, and rate variability.

p = inputParser;
addParameter(p,'RR',15);
addParameter(p,'HR',70);
addParameter(p,'Duration',60);
addParameter(p,'SNR_dB',30);
addParameter(p,'FreqOffset',0);
addParameter(p,'CenterOffset',-0.20+0.15j);
addParameter(p,'CenterDrift',0);
addParameter(p,'Amplitude',0.45);
addParameter(p,'RespAmp_mm',4);
addParameter(p,'HeartAmp_mm',0.3);
addParameter(p,'RespHarmonic',0.2);
addParameter(p,'Carrier_Hz',5.94e9);
addParameter(p,'Mode','baseband');
addParameter(p,'Fs_out',100);
addParameter(p,'Fs_raw',1e6);
addParameter(p,'LowIF_Hz',1e5);
addParameter(p,'Seed',[]);
addParameter(p,'OutFile','');
parse(p,varargin{:});
o = p.Results;

mode = lower(o.Mode);
if ~any(strcmp(mode,{'baseband','lowif'}))
    error('Mode must be ''baseband'' or ''lowif''.');
end
if o.RR <= 0 || o.HR <= 0 || o.Duration <= 0
    error('RR, HR and Duration must be positive.');
end

% Random initial phases (drawn first, so that both modes share them).
if ~isempty(o.Seed)
    rng(o.Seed);
end
ph = 2*pi*rand(1,4);

lambda = 299792458 / o.Carrier_Hz;           % carrier wavelength, m
A      = o.Amplitude;
sig_out = A / 10^(o.SNR_dB/20);              % noise std at the Fs_out output (complex)

if strcmp(mode,'baseband')
    N = round(o.Duration*o.Fs_out);
    t = (0:N-1).'/o.Fs_out;
    iq = bb_signal(t,o,ph,lambda) + noise(N,sig_out);
    cfg.fs = o.Fs_out;
    cfg.tx_tone_hz = 0;
else
    N = round(o.Duration*o.Fs_raw);
    sig_in = sig_out*sqrt(o.Fs_raw/o.Fs_out);
    iq = complex(zeros(N,1));
    chunk = round(o.Fs_raw);                 % synthesize 1 s at a time
    for k0 = 1:chunk:N
        k = (k0:min(k0+chunk-1,N)).';
        t = (k-1)/o.Fs_raw;
        iq(k) = bb_signal(t,o,ph,lambda).*exp(1j*2*pi*o.LowIF_Hz*t) ...
              + noise(numel(k),sig_in);
    end
    cfg.fs = o.Fs_raw;
    cfg.tx_tone_hz = o.LowIF_Hz;
end

truth = struct( ...
    'RR_bpm', o.RR, 'HR_bpm', o.HR, 'Duration_s', o.Duration, ...
    'SNR_dB', o.SNR_dB, 'FreqOffset_Hz', o.FreqOffset, ...
    'CenterOffset', o.CenterOffset, 'CenterDrift', o.CenterDrift, ...
    'Amplitude', A, 'Carrier_Hz', o.Carrier_Hz, ...
    'RespPhaseAmp_rad', 4*pi/lambda*o.RespAmp_mm*1e-3, ...
    'HeartPhaseAmp_rad', 4*pi/lambda*o.HeartAmp_mm*1e-3, ...
    'Mode', mode, 'Seed', o.Seed);

if ~isempty(o.OutFile)
    if strcmp(mode,'lowif')
        rx_continuous = iq; %#ok<NASGU>
        try
            save(o.OutFile,'rx_continuous','cfg','truth','-v7.3');
        catch
            save(o.OutFile,'rx_continuous','cfg','truth','-v7');   % e.g., GNU Octave
        end
    else
        save(o.OutFile,'iq','cfg','truth');
    end
end
end

% -------------------------------------------------------------------------
% BB_SIGNAL Noise-free complex baseband signal at the times t (column).
% -------------------------------------------------------------------------
function x = bb_signal(t, o, ph, lambda)
fr = o.RR/60;                                % respiratory frequency, Hz
fh = o.HR/60;                                % cardiac frequency, Hz

x_resp  = o.RespAmp_mm*1e-3 * ( sin(2*pi*fr*t + ph(1)) ...
        + o.RespHarmonic*sin(4*pi*fr*t + ph(2)) );
x_heart = o.HeartAmp_mm*1e-3 * sin(2*pi*fh*t + ph(3));

phi    = ph(4) + (4*pi/lambda)*(x_resp + x_heart);   % round-trip phase
center = o.CenterOffset + o.CenterDrift*(t/o.Duration);

x = (center + o.Amplitude*exp(1j*phi)).*exp(1j*2*pi*o.FreqOffset*t);
end

% -------------------------------------------------------------------------
% NOISE White complex Gaussian noise (column) with total std sigma.
% -------------------------------------------------------------------------
function n = noise(N, sigma)
if sigma == 0
    n = zeros(N,1);
else
    n = sigma*(randn(N,1) + 1j*randn(N,1))/sqrt(2);
end
end
