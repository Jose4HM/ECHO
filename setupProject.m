function projectDir = setupProject()

    projectDir = fileparts(mfilename('fullpath'));

    addpath(genpath(fullfile(projectDir, 'src')));

    fprintf('Rutas del proyecto configuradas correctamente.\n');

end