% Search for a recording with accepted RR and rejected HR
projectDir = fileparts(fileparts(mfilename('fullpath')));
addpath(projectDir);
setupProject();
data = fullfile(projectDir, 'data');

archivos = dir(fullfile(data, '**', 'S*.mat'));

archivo_rechazado = '';

for k = 1:numel(archivos)

    nombre = archivos(k).name;

    if isempty(regexp(nombre,'^S\d+_\d+\.mat$','once'))
        continue;
    end

    ruta = fullfile(archivos(k).folder,nombre);

    try

        [rr_test,hr_test,info_test] = ...
            replotear(ruta,false);

        if isfinite(rr_test) && ...
                isnan(hr_test) && ...
                info_test.hr_low_confidence && ...
                isfinite(info_test.hr_candidate_bpm)

            archivo_rechazado = ruta;

            fprintf('\nSELECTED RECORDING: %s\n',nombre);
            fprintf('RR accepted: %.2f breaths/min\n',rr_test);
            fprintf('HR candidate: %.2f bpm\n', ...
                info_test.hr_candidate_bpm);
            fprintf('HR output: NaN\n');

            break;

        end

    catch ME

        fprintf('Error in %s: %s\n',nombre,ME.message);

    end

end

if isempty(archivo_rechazado)
    warning('No recording satisfies the selection criteria.');
end
