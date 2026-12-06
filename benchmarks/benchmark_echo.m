function T = benchmark_echo(archivos, n_rep)
%BENCHMARK_ECHO Execution time and data reduction of the offline ECHO pipeline.
%   Run after setupProject.m, in a MATLAB session with nothing else open.
if nargin < 2, n_rep = 5; end
archivos = cellstr(archivos);
n = numel(archivos);
[dur_s, raw_MB, out_kB, t_fe, t_pv] = deal(zeros(n,1));
iq = []; Fs = [];                       % evalc creates these in this workspace

for k = 1:n
    S = load(archivos{k});
    if isfield(S,'rx_continuous'), rx = S.rx_continuous; else, rx = S.rx; end
    cfg = S.cfg;
    dur_s(k) = numel(rx)/cfg.fs;
    w = whos('rx');  raw_MB(k) = w.bytes/2^20;

    tf = zeros(n_rep+1,1);  tp = zeros(n_rep+1,1);   % first run = warm-up
    for r = 1:n_rep+1
        tic;  evalc('[iq, Fs] = frontend_dsp(rx, cfg);');  tf(r) = toc;
        if r == 1
            dHP = designfilt('highpassiir','FilterOrder',4, ...
                'HalfPowerFrequency',0.04,'SampleRate',Fs);
            dLP = designfilt('lowpassiir','FilterOrder',4, ...
                'HalfPowerFrequency',0.8,'SampleRate',Fs);
        end
        tic;  evalc('processing_vital_signs(iq, Fs, dHP, dLP);');  tp(r) = toc;
    end
    w = whos('iq');  out_kB(k) = w.bytes/2^10;
    t_fe(k) = median(tf(2:end));  t_pv(k) = median(tp(2:end));
end

T = table(string(archivos(:)), dur_s, raw_MB, out_kB, raw_MB*1024./out_kB, ...
    t_fe, t_pv, t_fe+t_pv, (t_fe+t_pv)./dur_s, ...
    'VariableNames',{'File','Duration_s','Raw_MB','Output_kB','Reduction', ...
    'T_frontend_s','T_processing_s','T_total_s','TimeOverDuration'});
disp(T)
fprintf('Median: front-end %.2f s | processing %.2f s | total %.2f s (%.3f x duration)\n', ...
    median(T.T_frontend_s), median(T.T_processing_s), ...
    median(T.T_total_s), median(T.TimeOverDuration));
end