%% make_XDream_morph_levels.m
% Makes n morph levels between the LEI and MEI of image pair N by SLERP (or linear)
% interpolation in FC6 latent space, and renders every level with the FC6 generator.
% Inputs (in srcFolder): N_codes.mat (z_LEI, z_MEI = 1 x 4096 codes), N_LEI.png, N_MEI.png
% Saves PNGs as
%   LEI_0, LEI_1, ..., LEI_mid, MEI_mid, ..., MEI_1, MEI_0
% LEI_0 = regenerated LEI (t = 0), MEI_0 = regenerated MEI (t = 1).
% With odd n, LEI_mid and MEI_mid are the same middle image (LEI_4 = MEI_4 when n = 9).
% Output folder (in the current MATLAB folder):
%   yymmdd_<label>_HHMM_morphs_img<N>_n<n_levels>
% where <label> is the next free letter (a, b, c, ...) among today's folders.
clear; clc;

%% ---------------- Settings ----------------
imgIdx    = 99;      % N = index of the image pair to morph
n_levels  = 9;      % number of morph levels (incl. both endpoints)
useSlerp  = true;   % true = Slerp (XDream slerp on the full code vector), false = linear blend
srcFolder = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\NIMHMonkeyLogic20x2E4@2.4.2\task\Behavior_MonkeyLogic\18_NED_MorphLevels\synthetic_img_robustR50_layer3_0_central_2026-11-23_14-20-59';

G = FC6Generator('matlabGANfc6.mat');   % put the path to this matfile here

%% ---------------- Output folder: yymmdd_<label>_HHMM_<name> ----------------
nowDT    = datetime('now');
dateStr  = char(nowDT, 'yyMMdd');    % e.g. 261022
timeStr  = char(nowDT, 'HHmm');      % e.g. 1645
baseName = sprintf('morphs_img%d_n%d', imgIdx, n_levels);

% Find labels already used today (files or folders named yymmdd_<letter>_...)
existing = dir(fullfile(pwd, [dateStr '_*']));
used = '';
for i = 1:numel(existing)
    tok = regexp(existing(i).name, ['^' dateStr '_([a-z])_'], 'tokens', 'once');
    if ~isempty(tok), used(end+1) = tok{1}; end %#ok<AGROW>
end
if isempty(used)
    label = 'a';
else
    label = char(max(used) + 1);
end
if label > 'z'
    error('All labels a-z are already used for %s.', dateStr);
end

outFolder = fullfile(pwd, sprintf('%s_%s_%s_%s', dateStr, label, timeStr, baseName));
mkdir(outFolder);
fprintf('Output folder: %s\n', outFolder);

%% ---------------- Load codes ----------------
codeFile = fullfile(srcFolder, sprintf('%d_codes.mat', imgIdx));
if ~isfile(codeFile), error('File not found: %s', codeFile); end
C = load(codeFile, 'z_LEI', 'z_MEI');
lei_z = double(C.z_LEI(:));     % 4096 x 1
mei_z = double(C.z_MEI(:));

%% ---------------- Morph levels ----------------
% t = 0 -> LEI, t = 1 -> MEI
if n_levels == 9
    t = [0, 0.08, 0.18, 0.32, 0.50, 0.68, 0.82, 0.92, 1];   % denser near the endpoints
else
    t = linspace(0, 1, n_levels);
end

mid = ceil(n_levels/2);            % 5 when n = 9
levelNames = strings(n_levels, 1); % file name(s) for each level, for the log
figure('Name', sprintf('Image %d: LEI -> MEI morph levels', imgIdx));
for k = 1:n_levels
    fprintf('Level %d/%d (t = %.3f)\n', k, n_levels, t(k));
    if useSlerp
        z = slerp(lei_z, mei_z, t(k));
    else
        z = (1 - t(k))*lei_z + t(k)*mei_z;
    end
    img = render_fc6(G, z');            % 1 x 4096 -> uint8 image

    % File name(s)
    names = {};
    if k <= mid,                names{end+1} = sprintf('LEI_%d', k - 1); end          %#ok<SAGROW>
    if k >= n_levels - mid + 1, names{end+1} = sprintf('MEI_%d', n_levels - k); end   %#ok<SAGROW>
    for j = 1:numel(names)
        imwrite(img, fullfile(outFolder, [names{j} '.png']));
    end
    levelNames(k) = strjoin(names, ' / ');

    % Check: endpoints should match the saved MEI/LEI PNGs
    if k == 1 || k == n_levels
        if k == 1, ref = fullfile(srcFolder, sprintf('%d_LEI.png', imgIdx));
        else,      ref = fullfile(srcFolder, sprintf('%d_MEI.png', imgIdx)); end
        if isfile(ref)
            refImg = double(imread(ref));
            d = max(abs(double(img(:)) - refImg(:)));
            fprintf('  max |pixel diff| vs %s: %g\n', ref, d);
        end
    end

    % Preview
    subplot(1, n_levels, k);
    imshow(img);
    title(sprintf('%s\nt=%.2f', levelNames(k), t(k)), 'Interpreter', 'none', 'FontSize', 7);
end

%% ---------------- Save the morph (t) values ----------------
if useSlerp, method = "slerp"; else, method = "linear"; end
T = table((1:n_levels)', t(:), levelNames, repmat(method, n_levels, 1), ...
    'VariableNames', {'level', 't', 'file', 'method'});
writetable(T, fullfile(outFolder, 'morph_levels.csv'));
save(fullfile(outFolder, 'morph_levels.mat'), 't', 'T', 'n_levels', 'method', ...
    'imgIdx', 'srcFolder');

fprintf('Done. Saved to:\n%s\n', outFolder);

%% ---------------- Helper functions ----------------
function c = slerp(a, b, t)
% Spherical interpolation on the full (unnormalized) code vector.
    omega = acos( max(-1, min(1, dot(a/norm(a), b/norm(b)))) );
    if abs(sin(omega)) < 1e-6           % nearly parallel -> linear
        c = (1-t)*a + t*b;
    else
        c = (sin((1-t)*omega)*a + sin(t*omega)*b) / sin(omega);
    end
end

function img = render_fc6(G, z)
% Renders one 1 x 4096 code with the FC6 generator and returns a uint8 image.
    img = squeeze(G.visualize(z));
    if ~isa(img, 'uint8')
        img = double(img);
        if max(img(:)) <= 1.5, img = img * 255; end
        img = uint8(max(0, min(255, img)));
    end
end