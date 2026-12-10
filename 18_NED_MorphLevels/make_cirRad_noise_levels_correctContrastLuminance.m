%% make_cirRad_noise_levels.m
% Makes n_levels noise levels between cir0.png (LEI) and rad0.png (MEI).
% Saved as LEI_0, LEI_1, ..., LEI_mid, MEI_mid, ..., MEI_1, MEI_0
% (LEI_mid = MEI_mid = the same full-noise image).
%
% Matched at EVERY level, for cir and rad alike, inside the circular aperture:
%   - mean luminance       (= background grey, bgLevel)
%   - RMS contrast         (= targetRMS, also after clipping: see render())
%   - spatial-frequency content: the noise has the same (radially averaged)
%     amplitude spectrum as the stimuli, so contrast stays matched after any
%     blur, i.e. at the spatial frequencies V4 cells actually respond to
%   - spatial contrast profile (matchEnvelope = true): the noise is weighted by
%     the stimuli's contrast-vs-radius profile, so centre and edge contrast are
%     the same at every level
% Only the signal-to-noise ratio changes.
%
% Pixel values are mixed linearly, so mean LUMINANCE is matched only on a
% gamma-corrected (linearised) screen. Check the rig's gamma.
%
% Output folder (current MATLAB folder): yymmdd_<label>_HHMM_noise_cirRad_n<n>
% with the PNGs, noise_levels.csv/.mat (SNR and stats per image) and
% preview_levels.png.
clear; clc;

%% ---------------- Settings ----------------
srcFolder  = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\NIMHMonkeyLogic20x2E4@2.4.2\task\Behavior_MonkeyLogic\15_RFmap_stimShow_DMS_DiffLatency\stimulus';
leiName    = 'cir0.png'; % LEI = circular
meiName    = 'rad0.png'; % MEI = radial

% Signed positions along the cir (-1) ... noise (0) ... rad (+1) continuum.
% Must be symmetric with 0 in the middle; noise fraction p = 1 - |level|.
levels     = [-1, -0.92, -0.70, -0.40, 0, 0.40, 0.70, 0.92, 1];

bgLevel       = 0.5;    % grey background (0-1) = mean luminance inside the circle
radiusFrac    = 1.0;    % circle radius as a fraction of half the image's shorter side
edgeWidth     = 0;      % soft cosine edge width (px); 0 = hard edge
targetRMS     = [];     % RMS contrast inside the circle (0-1 units); [] = lower of the two stimuli's own
matchEnvelope = true;   % weight noise by the stimuli's contrast-vs-radius profile
envSmoothPx   = 5;      % smoothing (px) of that profile
nIterClip     = 20;     % iterations that restore mean and RMS after clipping
seed          = 1;      % random seed (saved)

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
fprintf('Original RMS contrast: cir = %.4f, rad = %.4f -> target = %.4f\n', rmsLEI, rmsMEI, targetRMS);

stims    = {unit_rms(lei_img, core) .* win, unit_rms(mei_img, core) .* win};
stimTag  = {'LEI', 'MEI'};
stimFile = {leiName, meiName};

%% ---------------- Noise with the stimuli's spectrum and contrast profile ----------------
% 1) Radially averaged amplitude spectrum, averaged over cir and rad
fx = [0:ceil(W/2)-1, -floor(W/2):-1] / W;
fy = [0:ceil(H/2)-1, -floor(H/2):-1]' / H;
[FX, FY] = meshgrid(fx, fy);
fr  = hypot(FX, FY);
nb  = 200;
bin = min(floor(fr / max(fr(:)) * nb) + 1, nb);
cnt = max(accumarray(bin(:), 1, [nb 1]), 1);
P   = zeros(nb, 1);
for s = 1:2
    Ps = abs(fft2(stims{s})) .^ 2;
    P  = P + accumarray(bin(:), Ps(:), [nb 1]) ./ cnt;
end
Aiso = sqrt(P / 2);
Aiso = Aiso(bin);                        % H x W amplitude map

% 2) Contrast-vs-radius profile, averaged over cir and rad, smoothed
rb   = round(r) + 1;
nR   = max(rb(:));
cntR = max(accumarray(rb(:), 1, [nR 1]), 1);
env  = zeros(nR, 1);
for s = 1:2
    env = env + accumarray(rb(:), stims{s}(:) .^ 2, [nR 1]) ./ cntR;
end
env  = sqrt(env / 2);
hw   = ceil(3 * envSmoothPx);
k    = exp(-(-hw:hw)' .^ 2 / (2 * envSmoothPx ^ 2));  k = k / sum(k);
env  = conv([repmat(env(1), hw, 1); env; repmat(env(end), hw, 1)], k, 'valid');
E    = env(rb) .* win;

% 3) One noise image per level (shared by cir and rad): stimulus spectrum,
%    random phase, then the contrast profile
nPer = ceil(n_levels / 2);
p    = 1 - abs(levels(1:nPer));          % noise fraction: 0 = pure stimulus, 1 = full noise
rng(seed);
noises = cell(nPer, 1);
for kk = 1:nPer
    ph = angle(fft2(randn(H, W)));       % random phase with Hermitian symmetry
    nz = real(ifft2(Aiso .* exp(1i * ph)));
    if matchEnvelope, nz = nz .* E; end
    noises{kk} = unit_rms(nz, core) .* win;
end

%% ---------------- Make the levels ----------------
rows = {};
imgs = cell(2, nPer);
for s = 1:2
    for kk = 1:nPer
        mix = (1 - p(kk)) * stims{s} + p(kk) * noises{kk};
        [img, clippedPct] = render(mix, win, core, bgLevel, targetRMS, nIterClip);
        imgs{s, kk} = img;

        snr    = (1 - p(kk))^2 / p(kk)^2;          % signal/noise power (both unit RMS)
        snr_dB = 10 * log10(snr);                  % Inf at level 0, -Inf at full noise

        st   = img_stats(img, core, r, R);
        name = sprintf('%s_%d', stimTag{s}, kk - 1);
        imwrite(im2uint8(img), fullfile(outFolder, [name '.png']));

        rows(end+1, :) = {string(stimFile{s}), string(stimTag{s}), kk - 1, p(kk), ...
            snr, snr_dB, st.mean, st.rms, st.rmsBlur1p5, st.rmsBlur3, ...
            st.rmsCentre, st.rmsOuter, clippedPct, string(name)}; %#ok<SAGROW>
        fprintf('%s  p = %.2f  SNR = %6.2f dB  mean = %.4f  RMS = %.4f  RMS blur3 = %.4f  centre/outer = %.3f/%.3f  clipped = %.2f%%\n', ...
            name, p(kk), snr_dB, st.mean, st.rms, st.rmsBlur3, st.rmsCentre, st.rmsOuter, clippedPct);
    end
end

%% ---------------- Save SNR values and stats ----------------
T = cell2table(rows, 'VariableNames', {'source', 'stim', 'level', 'noise_frac', ...
    'SNR', 'SNR_dB', 'mean_lum', 'rms_contrast', 'rms_blur1p5', 'rms_blur3', ...
    'rms_centre', 'rms_outer', 'clipped_pct', 'file'});
writetable(T, fullfile(outFolder, 'noise_levels.csv'));
mask = win;
save(fullfile(outFolder, 'noise_levels.mat'), 'T', 'p', 'levels', 'n_levels', 'nPer', 'seed', ...
    'bgLevel', 'radiusFrac', 'edgeWidth', 'targetRMS', 'matchEnvelope', 'envSmoothPx', ...
    'mask', 'leiName', 'meiName', 'srcFolder');

%% ---------------- Look at the levels ----------------
% Order along the continuum: LEI_0 ... LEI_mid(=MEI_mid) ... MEI_0
order = [ones(1, nPer); 1:nPer]';
order = [order; [2 * ones(nPer - 1, 1), (nPer-1:-1:1)']];
names = arrayfun(@(i) sprintf('%s_%d', stimTag{order(i,1)}, order(i,2) - 1), 1:n_levels, 'UniformOutput', false);

f1 = figure('Name', 'cir / rad noise levels', 'Color', 'w', 'Position', [50 300 220*n_levels 300]);
tl = tiledlayout(f1, 1, n_levels, 'TileSpacing', 'compact', 'Padding', 'compact');
for i = 1:n_levels
    nexttile(tl);
    imshow(imgs{order(i,1), order(i,2)});
    title(sprintf('%s\np = %.2f', names{i}, p(order(i,2))), 'Interpreter', 'none', 'FontSize', 9);
end
exportgraphics(f1, fullfile(outFolder, 'preview_levels.png'), 'Resolution', 150);

% Stats vs level: every line should be flat if matching worked
f2 = figure('Name', 'Matching check', 'Color', 'w', 'Position', [50 50 1100 300]);
vars  = {'mean_lum', 'rms_contrast', 'rms_blur3', 'rms_centre', 'rms_outer'};
for v = 1:numel(vars)
    subplot(1, numel(vars), v); hold on;
    for s = 1:2
        sel = T.stim == stimTag{s};
        plot(T.noise_frac(sel), T.(vars{v})(sel), '-o', 'DisplayName', stimTag{s});
    end
    xlabel('noise fraction p'); title(vars{v}, 'Interpreter', 'none');
    yl = ylim; ylim(mean(yl) + [-1 1] * max(diff(yl), 0.02 * mean(yl)));
end
legend('Location', 'best');

if max(T.clipped_pct) > 3
    warning('Up to %.1f%% of pixels clipped; lower targetRMS.', max(T.clipped_pct));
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

function [img, clipPct] = render(mix, win, core, bg, tgt, nIter)
% Scales mix to RMS tgt around mean bg inside the circle, then clips to 0-1.
% Clipping lowers RMS and can shift the mean, so scale and offset are
% corrected iteratively until the CLIPPED image has mean bg and RMS tgt.
    sc  = tgt / std(mix(core), 1);
    off = 0;
    for it = 1:nIter
        img = min(max(bg + win .* (off + sc * mix), 0), 1);
        c   = img(core);
        sc  = sc * tgt / std(c, 1);
        off = off + (bg - mean(c));
    end
    raw     = bg + win .* (off + sc * mix);
    clipPct = 100 * mean(raw(core) < 0 | raw(core) > 1);
    img     = min(max(raw, 0), 1);
end

function st = img_stats(img, core, r, R)
% Mean and RMS contrast inside the circle, RMS after blur (what survives at
% coarser spatial scales), and RMS in the centre and outer ring.
    st.mean       = mean(img(core));
    st.rms        = std(img(core), 1);
    b             = imgaussfilt(img, 1.5);  st.rmsBlur1p5 = std(b(core), 1);
    b             = imgaussfilt(img, 3);    st.rmsBlur3   = std(b(core), 1);
    st.rmsCentre  = std(img(r < R/3), 1);
    st.rmsOuter   = std(img(r > 2*R/3 & core), 1);
end