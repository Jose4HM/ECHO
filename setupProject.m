function projectDir = setupProject()

projectDir = fileparts(mfilename('fullpath'));


echoDir = fileparts(mfilename('fullpath'));

addpath(genpath(echoDir));

fprintf('Rutas del proyecto configuradas correctamente.\n');

end