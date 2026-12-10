%% make_cirRad_noise_levels.m
% Makes n_levels noise levels in total between cir0.png (LEI) and rad0.png (MEI)
% by mixing each stimulus with WHITE noise inside a circular aperture. Outside
% the circle (the four corners) every image is a uniform grey background.
% Saved as
%   LEI_0, LEI_1, ..., LEI_mid, MEI_mid, ..., MEI_1, MEI_0
% LEI_0 = pure cir, MEI_0 = pure rad, LEI_mid = MEI_mid = the same full-noise image.
%
% Matching (inside the circle, at every level, for cir and rad):
%   - mean luminance = background grey (bgLevel), always
%   - contrast, chosen with matchContrast:
%       'pixel'   : RMS contrast of the pixels = targetRMS (as in the original code).
%                   With fine noise, the contrast left after blurring
%                   (what the eye and V4 can resolve) falls as noise rises.
%       'visible' : RMS contrast after a Gaussian blur of visibleBlurPx = the
%                   pure stimulus's value. Visible contrast is then matched, and
%                   pixel RMS rises with noise (more speckle). Needs a coarser
%                   grain (noiseGrainPx >= 4) to avoid heavy clipping at full noise.
%   Both can't be matched with white noise: its contrast sits at finer scales
%   than the stimulus's, so fixing one changes the other.
%   Clipping to 0-1 is corrected for: scale and offset are re-fit until the
%   clipped image has exactly the target mean and contrast.
%
% noiseGrainPx sets the size of the noise "pixels" (1 = finest white noise,
% 2-4 = blockier white noise, which keeps more of its contrast when blurred).
%
% Pixel values are mixed linearly, so mean LUMINANCE is exactly matched on a
% gamma-corrected screen (and within ~1% on an uncorrected gamma-2.2 screen).
%
% Output folder (in the current MATLAB folder):
%   yymmdd_<label>_HHMM_noise_cirRad_n<n_levels>
% with the PNGs, noise_levels.csv/.mat and preview_levels.png.
clear; clc;

%% ---------------- Settings ----------------
srcFolder  = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\NIMHMonkeyLogic20x2E4@2.4.2\task\Behavior_MonkeyLogic\15_RFmap_stimShow_DMS_DiffLatency\stimulus';
leiName    = 'cir0.png'; % LEI = circular
meiName    = 'rad0.png'; % MEI = radial

% Signed positions along cir (-1) ... noise (0) ... rad (+1); noise fraction p = 1 - |level|
levels     = [-1, -0.92, -0.70, -0.40, 0, 0.40, 0.70, 0.92, 1];

bgLevel       = 0.5;       % grey background (0-1); also the mean inside the circle
radiusFrac    = 1.0;       % circle radius as a fraction of half the image's shorter side
edgeWidth     = 0;         % soft cosine edge width (px); 0 = hard edge
noiseType     = 'gaussian';% 'gaussian' or 'uniform' white noise
noiseGrainPx  = 1;         % noise pixel size (1 = finest; 2-4 = blockier)
matchContrast = 'visible';%'pixel';   % 'pixel' or 'visible' (see header)
visibleBlurPx = 3;         % blur SD (px) that defines 'visible' contrast
targetRMS     = [];        % 'pixel': target RMS (0-1 units); [] = lower of the two stimuli's own
nIterClip     = 25;        % iterations that restore mean and contrast after clipping
seed          = 1;         % random seed (saved)

%% ---------------- Output folder: yymmdd_<label>_HHMM_<name> ----------------
n_levels = numel(levels);
if mod(n_levels, 2) == 0 || levels(ceil(n_levels/2)) ~= 0
    error('levels must have an odd number of entries with 0 in the middle.');
end
nowDT    = datetime('now');
dateStr  = char(nowDT, 'yyMMdd');
timeStr  = char(nowDT, 'HHmm');
baseName = sprintf('noise_cirRad_n%d', n_levels);

existing = dir(fullfile(pwd, [dateStr '_*']));
used = '';
for i = 1:numel(existing)
    tok = regexp(existing(i).name, ['^' dateStr '_([a-z])_'], 'tokens', 'once');
    if ~isempty(tok), used(end+1) = tok{1}; end %#ok<AGROW>
end
if isempty(used), label = 'a'; else, label = char(max(used) + 1); end
if label > 'z', error('All labels a-z are already used for %s.', dateStr); end

outFolder = fullfile(pwd, sprintf('%s_%s_%s_%s', dateStr, label, timeStr, baseName));
mkdir(outFolder);
fprintf('Output folder: %s\n', outFolder);

%% ---------------- Load images (grayscale, 0-1) ----------------
lei_img = load_gray(fullfile(srcFolder, leiName));
mei_img = load_gray(fullfile(srcFolder, meiName));
if ~isequal(size(lei_img), size(mei_img))
    error('%s and %s must be the same size.', leiName, meiName);
end
[H, W] = size(lei_img);

%% ---------------- Circular aperture ----------------
[X, Y] = meshgrid(1:W, 1:H);
r   = hypot(X - (W+1)/2, Y - (H+1)/2);
R   = radiusFrac * min(H, W) / 2;
win = double(r <= R - edgeWidth);
if edgeWidth > 0
    ramp = r > R - edgeWidth & r <= R;
    win(ramp) = 0.5 * (1 + cos(pi * (r(ramp) - (R - edgeWidth)) / edgeWidth));
end
core = r <= R - edgeWidth;               % pixels used for stats

%% ---------------- Normalise stimuli (zero mean, unit RMS inside circle) ----------------
rmsLEI = std(lei_img(core), 1);
rmsMEI = std(mei_img(core), 1);
if isempty(targetRMS), targetRMS = min(rmsLEI, rmsMEI); end
stims    = {unit_rms(lei_img, core) .* win, unit_rms(mei_img, core) .* win};
stimTag  = {'LEI', 'MEI'};
stimFile = {leiName, meiName};

pixStat  = @(z) std(z(core), 1);
visStat  = @(z) blur_rms(z, visibleBlurPx, core);
switch lower(matchContrast)
    case 'pixel'
        statFun = pixStat;
        target  = targetRMS;
    case 'visible'
        statFun = visStat;
        % visible contrast of the pure stimuli at targetRMS (lower of the two)
        target  = min(visStat(targetRMS * stims{1}), visStat(targetRMS * stims{2}));
    otherwise
        error('matchContrast must be ''pixel'' or ''visible''.');
end
fprintf('Original RMS: cir = %.4f, rad = %.4f. Matching %s contrast = %.4f\n', ...
    rmsLEI, rmsMEI, matchContrast, target);

%% ---------------- White noise (one per level, shared by cir and rad) ----------------
nPer = ceil(n_levels / 2);
p    = 1 - abs(levels(1:nPer));          % noise fraction: 0 = pure stimulus, 1 = full noise
rng(seed);
noises = cell(nPer, 1);
hS = ceil(H / noiseGrainPx);  wS = ceil(W / noiseGrainPx);
for k = 1:nPer
    switch lower(noiseType)
        case 'gaussian', nz = randn(hS, wS);
        case 'uniform',  nz = rand(hS, wS) - 0.5;
        otherwise, error('noiseType must be ''gaussian'' or ''uniform''.');
    end
    nz = kron(nz, ones(noiseGrainPx));   % blocks of noiseGrainPx x noiseGrainPx
    nz = nz(1:H, 1:W);
    noises{k} = unit_rms(nz, core) .* win;
end

%% ---------------- Make the levels ----------------
rows = {};
imgs = cell(2, nPer);
for s = 1:2
    for k = 1:nPer
        sig = (1 - p(k)) * stims{s};
        nz  = p(k) * noises{k};
        mix = sig + nz;
        [img, clippedPct] = render(mix, win, core, bgLevel, target, statFun, nIterClip);
        imgs{s, k} = img;

        % SNR (power ratio inside the circle) of the components used
        snr    = var(sig(core), 1) / var(nz(core), 1);   % Inf at level 0, 0 at full noise
        snr_dB = 10 * log10(snr);

        st   = img_stats(img, core, r, R, visibleBlurPx);
        name = sprintf('%s_%d', stimTag{s}, k - 1);
        imwrite(im2uint8(img), fullfile(outFolder, [name '.png']));

        rows(end+1, :) = {string(stimFile{s}), string(stimTag{s}), k - 1, p(k), ...
            snr, snr_dB, st.mean, st.rms, st.rmsVisible, st.rmsCentre, st.rmsOuter, ...
            clippedPct, string(name)}; %#ok<SAGROW>
        fprintf('%s  p = %.2f  SNR = %7.2f dB  mean = %.4f  RMS = %.4f  visible RMS = %.4f  clipped = %.2f%%\n', ...
            name, p(k), snr_dB, st.mean, st.rms, st.rmsVisible, clippedPct);
    end
end

%% ---------------- Save SNR values and stats ----------------
T = cell2table(rows, 'VariableNames', {'source', 'stim', 'level', 'noise_frac', ...
    'SNR', 'SNR_dB', 'mean_lum', 'rms_contrast', 'rms_visible', 'rms_centre', ...
    'rms_outer', 'clipped_pct', 'file'});
writetable(T, fullfile(outFolder, 'noise_levels.csv'));
mask = win;
save(fullfile(outFolder, 'noise_levels.mat'), 'T', 'p', 'levels', 'n_levels', 'nPer', 'seed', ...
    'noiseType', 'noiseGrainPx', 'matchContrast', 'visibleBlurPx', 'target', 'targetRMS', ...
    'bgLevel', 'radiusFrac', 'edgeWidth', 'mask', 'leiName', 'meiName', 'srcFolder');

%% ---------------- Look at the levels ----------------
% Along the continuum: LEI_0 ... LEI_mid (= MEI_mid) ... MEI_0
order = [ones(nPer, 1), (1:nPer)'; 2 * ones(nPer - 1, 1), (nPer-1:-1:1)'];
f1 = figure('Name', 'cir / rad noise levels', 'Color', 'w', 'Position', [50 300 220*n_levels 300]);
tl = tiledlayout(f1, 1, n_levels, 'TileSpacing', 'compact', 'Padding', 'compact');
for i = 1:n_levels
    nexttile(tl);
    imshow(imgs{order(i,1), order(i,2)});
    title(sprintf('%s_%d\np = %.2f', stimTag{order(i,1)}, order(i,2) - 1, p(order(i,2))), ...
        'Interpreter', 'none', 'FontSize', 9);
end
exportgraphics(f1, fullfile(outFolder, 'preview_levels.png'), 'Resolution', 150);

% Stats vs noise: the matched measures should be flat lines
f2 = figure('Name', 'Matching check', 'Color', 'w', 'Position', [50 50 1000 280]);
vars = {'mean_lum', 'rms_contrast', 'rms_visible', 'clipped_pct'};
for v = 1:numel(vars)
    subplot(1, numel(vars), v); hold on;
    for s = 1:2
        sel = T.stim == stimTag{s};
        plot(T.noise_frac(sel), T.(vars{v})(sel), '-o', 'DisplayName', stimTag{s});
    end
    xlabel('noise fraction p'); title(vars{v}, 'Interpreter', 'none');
end
legend('Location', 'best');

if max(T.clipped_pct) > 5
    warning(['Up to %.1f%% of pixels clipped. For matchContrast = ''visible'', ' ...
        'increase noiseGrainPx or lower targetRMS.'], max(T.clipped_pct));
end
fprintf('Done. Saved to:\n%s\n', outFolder);

%% ---------------- Helper functions ----------------
function img = load_gray(f)
% Reads an image as grayscale double in [0, 1].
    img = im2double(imread(f));
    if size(img, 3) == 3
        img = rgb2gray(img);
    elseif size(img, 3) > 1
        img = img(:, :, 1);
    end
end

function z = unit_rms(img, core)
% Zero mean and unit RMS inside the aperture.
    z = img - mean(img(core));
    z = z / std(z(core), 1);
end

function [img, clipPct] = render(mix, win, core, bg, target, statFun, nIter)
% Scales mix around bg so that statFun(image - bg) = target and the mean inside
% the circle = bg, then clips to 0-1. Because clipping lowers contrast and can
% shift the mean, scale and offset are re-fit until the CLIPPED image matches.
    sc  = target / statFun(mix);
    off = 0;
    for it = 1:nIter
        img = min(max(bg + win .* (off + sc * mix), 0), 1);
        sc  = sc * target / statFun(img - bg);
        off = off + (bg - mean(img(core)));
    end
    raw     = bg + win .* (off + sc * mix);
    clipPct = 100 * mean(raw(core) < 0 | raw(core) > 1);
    img     = min(max(raw, 0), 1);
end

function s = blur_rms(z, blurPx, core)
% RMS inside the circle after a Gaussian blur ('visible' contrast).
    b = imgaussfilt(z, blurPx);
    s = std(b(core), 1);
end

function st = img_stats(img, core, r, R, blurPx)
% Mean and RMS contrast inside the circle, visible (blurred) RMS, and RMS in
% the centre and outer ring.
    st.mean       = mean(img(core));
    st.rms        = std(img(core), 1);
    b             = imgaussfilt(img, blurPx);
    st.rmsVisible = std(b(core), 1);
    st.rmsCentre  = std(img(r < R/3), 1);
    st.rmsOuter   = std(img(r > 2*R/3 & core), 1);
end