clear; clc;

%% Load comparison data
archivo = fullfile(fileparts(mfilename('fullpath')), 'comparation_ECHO_vs_basic.xlsx');
T = readtable(archivo,'Sheet','Detalle');

B = 20000;
rng(20261124,'twister');

%% RR
[delta_RR, IC_RR] = cluster_bootstrap( ...
    T,'RR_referencia','RR_basico','RR_ECHO',B);

%% HR
[delta_HR, IC_HR] = cluster_bootstrap( ...
    T,'HR_referencia','HR_basico','HR_ECHO',B);

%% Results
fprintf('\nRR:\n');
fprintf('Difference MAE: %.3f\n',delta_RR);
fprintf('95%% CI: [%.3f, %.3f]\n',IC_RR);

fprintf('\nHR:\n');
fprintf('Difference MAE: %.3f\n',delta_HR);
fprintf('95%% CI: [%.3f, %.3f]\n',IC_HR);


%% Local function
function [delta,CI] = cluster_bootstrap( ...
    T,refName,adName,echoName,B)

ref = T.(refName);
ad = T.(adName);
echo = T.(echoName);

valid = isfinite(ref) & ...
    isfinite(ad) & ...
    isfinite(echo);

participants = unique(T.Participante(valid));
nP = numel(participants);

% Observed paired MAE difference
delta = mean(abs(echo(valid)-ref(valid))) - ...
    mean(abs(ad(valid)-ref(valid)));

boot = nan(B,1);

for b = 1:B

    sampled = participants( ...
        randi(nP,nP,1));

    errAD = [];
    errECHO = [];

    for j = 1:nP

        idx = valid & ...
            T.Participante == sampled(j);

        errAD = [errAD; abs(ad(idx)-ref(idx))];
        errECHO = [errECHO; abs(echo(idx)-ref(idx))];

    end

    boot(b) = mean(errECHO)-mean(errAD);

end

CI = prctile(boot,[2.5 97.5]);

end
