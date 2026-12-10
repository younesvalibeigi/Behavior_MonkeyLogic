%% make_cirRad_walk_levels.m
% Noise levels between cir (LEI) and rad (MEI) with the SAME algorithm as the
% first monkey's stimuli (the "code you have to run" section):
%   cir_grating / rad_grating -> ablend (Gaussian fade to grey 127, alpha 2.7)
%   -> random walk: every step adds the same random matrix of -1/0/+1 to cir and
%      rad and holds pixel values in 0-255 (perturb_1_step) -> circular_mask.
%
% Difference: instead of saving 120 levels, the walk stops at given levels of
% CORRELATION WITH THE CLEAN IMAGE:
%   levels = [-1 -0.92 -0.70 -0.40 0 0.40 0.70 0.92 1]
%   |level| = correlation of the noisy image with its clean image (inside the circle)
%   1 = clean, 0 = no shape left (walk continues until the correlation is <= fullNoiseR)
% With levelMode = 'snr' the levels are read as in make_cirRad_noise_levels.m
% (p = 1 - |level|, SNR = (1-p)^2/p^2) and converted to the matching
% correlation r = sqrt(SNR/(1+SNR)); the walk then stops at that r.
% cir and rad share one walk, so each level has the same noise for both;
% the walk stops when the MEAN of the two correlations reaches the target.
%
% Saved as LEI_0, LEI_1, ..., LEI_mid, MEI_mid, ..., MEI_1, MEI_0
% (LEI_mid = MEI_mid = the same full-noise image: the end of the cir walk).
%
% Output folder (current MATLAB folder): yymmdd_<label>_HHMM_walk_cirRad_n<n>
% with the PNGs, noise_levels.csv/.mat and preview_levels.png.
%
% Speed: only pixels inside the circle are walked, as one int16 vector; the
% correlation is checked at growing intervals and the last stretch is redone
% one step at a time to stop at the exact step; optional GPU.
clear; clc;

%% ---------------- Settings ----------------
levels          = [-1, -0.92, -0.70, -0.40, 0, 0.40, 0.70, 0.92, 1];
levelMode       = 'correlation';  % how |level| is read:
                                  % 'correlation': |level| = correlation with the clean image
                                  % 'snr'        : same SNR as make_cirRad_noise_levels.m, where
                                  %                p = 1 - |level| and SNR = (1-p)^2 / p^2
fullNoiseR      = 0.01;   % "no shape left": correlation at which the middle level stops
imagesize       = 500;    % px
cyclesPerRadius = 7.5;    % circular grating (as before)
numberOfCycles  = 11;     % radial grating (as before)
alpha           = 2.7;    % ablend Gaussian (as before)
bgValue         = 127;    % grey background (as before)
saveRGB         = true;   % save 3-channel PNGs like the old stimuli
seed            = 1;      % random seed (saved)
maxSteps        = 300000; % safety limit on walk steps
useGPU          = false;  % true = run the walk on the GPU (Parallel Computing Toolbox)

%% ---------------- Output folder: yymmdd_<label>_HHMM_<name> ----------------
n_levels = numel(levels);
nPer     = ceil(n_levels / 2);
if mod(n_levels, 2) == 0 || levels(nPer) ~= 0
    error('levels must have an odd number of entries with 0 in the middle.');
end
a = abs(levels(1:nPer));                 % 1, 0.92, 0.70, 0.40, 0
if any(diff(a) >= 0)
    error('|levels| must decrease from the ends to the middle.');
end
% Target correlation with the clean image for each level.
% For image = gain*clean + noise:  SNR = r^2 / (1 - r^2)  and  r = sqrt(SNR / (1 + SNR))
switch lower(levelMode)
    case 'correlation'
        targets = a;
    case 'snr'
        p       = 1 - a;                              % noise fraction, as in the first code
        targets = (1 - p) ./ sqrt((1 - p).^2 + p.^2); % = sqrt(SNR/(1+SNR)), SNR = (1-p)^2/p^2
    otherwise
        error('levelMode must be ''correlation'' or ''snr''.');
end
targets(1)   = 1;
targets(end) = fullNoiseR;
targetSNR    = targets.^2 ./ (1 - targets.^2);        % Inf for the clean level
fprintf('levelMode = %s\n', levelMode);
for k = 1:nPer
    fprintf('  |level| %.2f -> target r = %.4f, target SNR = %.4g (%.2f dB)\n', ...
        a(k), targets(k), targetSNR(k), 10*log10(targetSNR(k)));
end

nowDT    = datetime('now');
dateStr  = char(nowDT, 'yyMMdd');
timeStr  = char(nowDT, 'HHmm');
baseName = sprintf('walk_cirRad_n%d', n_levels);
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

%% ---------------- Clean stimuli (same formulas as cir_grating, rad_grating, ablend) ----------------
N  = imagesize;
[X, Y] = meshgrid(1:N, 1:N);
xc = (N + 1) / 2;
rr = hypot(X - xc, Y - xc);
th = atan2(Y - xc, X - xc);
pixelperCycle = (N / 2) / cyclesPerRadius;
cir = uint8((sin(2*pi*rr/pixelperCycle + pi/2) + 1) * 128);   % cir_grating
rad = uint8((sin(th * numberOfCycles) + 1) * 127.5);          % rad_grating

n1 = (0:N-1)' - (N-1)/2;                                       % gausswin(N, alpha)
g1 = exp(-0.5 * (alpha * n1 / ((N-1)/2)).^2);
G  = g1 * g1';
cir0 = uint8(G .* double(cir) + (1 - G) * bgValue);           % ablend
rad0 = uint8(G .* double(rad) + (1 - G) * bgValue);

mask = hypot(X - N/2, Y - N/2) <= N/2;                         % circular_mask

%% ---------------- Random walk inside the circle ----------------
rng(seed);
C  = int16(cir0(mask));                  % cir pixels inside the circle
Rv = int16(rad0(mask));                  % rad pixels inside the circle
nPix = numel(C);
c0c = double(cir0(mask));  c0c = c0c - mean(c0c);
r0c = double(rad0(mask));  r0c = r0c - mean(r0c);
if useGPU
    C = gpuArray(C);  Rv = gpuArray(Rv);
    rnd = @() randi([-1 1], nPix, 1, 'int16', 'gpuArray');
else
    rnd = @() randi([-1 1], nPix, 1, 'int16');
end
corrTo  = @(x, ref) corr_centered(double(gather(x)), ref);
meanR   = @(C, Rv) (corrTo(C, c0c) + corrTo(Rv, r0c)) / 2;

states = cell(nPer, 2);  steps = zeros(nPer, 1);
states{1,1} = gather(C);  states{1,2} = gather(Rv);
total = 0;
tic;
for k = 2:nPer
    tgt = targets(k);
    % 1) coarse: walk in chunks (2% of the steps so far, at least 10)
    while true
        Cp = C;  Rp = Rv;  totalP = total;
        nS = max(10, round(0.02 * total));
        for s = 1:nS
            m  = rnd();
            C  = min(max(C + m, 0), 255);
            Rv = min(max(Rv + m, 0), 255);
        end
        total = total + nS;
        if meanR(C, Rv) <= tgt, break; end
        if total > maxSteps
            warning('maxSteps reached before correlation %.3f (now %.3f).', tgt, meanR(C, Rv));
            break;
        end
    end
    % 2) fine: redo the last chunk one step at a time and stop at the step
    %    whose correlation is closest to the target (not needed for full noise)
    if k < nPer
        C = Cp;  Rv = Rp;  total = totalP;
        rPrev = meanR(C, Rv);
        while true
            Cp = C;  Rp = Rv;
            m  = rnd();
            C  = min(max(C + m, 0), 255);
            Rv = min(max(Rv + m, 0), 255);
            total = total + 1;
            rNow = meanR(C, Rv);
            if rNow <= tgt
                if abs(rPrev - tgt) < abs(rNow - tgt)
                    C = Cp;  Rv = Rp;  total = total - 1;
                end
                break;
            end
            rPrev = rNow;
        end
    end
    states{k,1} = gather(C);  states{k,2} = gather(Rv);  steps(k) = total;
    fprintf('Level %d: target r = %.3f  reached after %d steps (%.1f s)\n', ...
        k - 1, tgt, total, toc);
end

%% ---------------- Save images and stats ----------------
stimTag = {'LEI', 'MEI'};
refs    = {c0c, r0c};
rows    = {};
imgs    = cell(2, nPer);
for s = 1:2
    for k = 1:nPer
        if k == nPer
            v = states{k, 1};            % shared full-noise image (end of the cir walk)
        else
            v = states{k, s};
        end
        img = uint8(bgValue * ones(N));
        img(mask) = uint8(v);
        imgs{s, k} = img;

        name = sprintf('%s_%d', stimTag{s}, k - 1);
        if saveRGB, imwrite(repmat(img, [1 1 3]), fullfile(outFolder, [name '.png']));
        else,       imwrite(img, fullfile(outFolder, [name '.png'])); end

        f   = double(img) / 255;
        fb  = imgaussfilt(f, 3);
        vd  = double(v);
        rOwn = corr_centered(vd, refs{s});
        snr  = rOwn^2 / (1 - rOwn^2);   % = var(gain*clean) / var(residual) of a regression on the clean image
        rows(end+1, :) = {string(stimTag{s}), k - 1, levels(k) * (s == 1) + levels(end-k+1) * (s == 2), ...
            targets(k), targetSNR(k), rOwn, snr, 10*log10(snr), corr_centered(vd, refs{3-s}), steps(k), ...
            mean(f(mask)), std(f(mask), 1), std(fb(mask), 1), ...
            100 * mean(vd == 0 | vd == 255), string(name)}; %#ok<SAGROW>
    end
end
T = cell2table(rows, 'VariableNames', {'stim', 'level', 'signed_level', 'target_r', 'target_SNR', ...
    'r_with_own_clean', 'SNR', 'SNR_dB', 'r_with_other_clean', 'walk_steps', 'mean_lum', ...
    'rms_contrast', 'rms_visible_blur3', 'saturated_pct', 'file'});
writetable(T, fullfile(outFolder, 'noise_levels.csv'));
disp(T);
save(fullfile(outFolder, 'noise_levels.mat'), 'T', 'levels', 'levelMode', 'targets', 'targetSNR', 'steps', 'seed', ...
    'fullNoiseR', 'imagesize', 'cyclesPerRadius', 'numberOfCycles', 'alpha', 'bgValue', 'mask');

%% ---------------- Look at the levels ----------------
order = [ones(nPer, 1), (1:nPer)'; 2 * ones(nPer - 1, 1), (nPer-1:-1:1)'];
f1 = figure('Name', 'cir / rad walk levels', 'Color', 'w', 'Position', [50 300 220*n_levels 300]);
tl = tiledlayout(f1, 1, n_levels, 'TileSpacing', 'compact', 'Padding', 'compact');
for i = 1:n_levels
    s = order(i, 1);  k = order(i, 2);
    nexttile(tl);
    imshow(imgs{s, k});
    sel = T.stim == stimTag{s} & T.level == k - 1;
    title(sprintf('%s_%d\nr = %.2f, SNR = %.1f dB', stimTag{s}, k - 1, ...
        T.r_with_own_clean(sel), T.SNR_dB(sel)), ...
        'Interpreter', 'none', 'FontSize', 9);
end
exportgraphics(f1, fullfile(outFolder, 'preview_levels.png'), 'Resolution', 150);
fprintf('Done in %.1f s. Saved to:\n%s\n', toc, outFolder);

%% ---------------- Helper ----------------
function r = corr_centered(x, refc)
% Pearson correlation of x with a reference that is already mean-subtracted.
    x = x - mean(x);
    r = (x' * refc) / sqrt((x' * x) * (refc' * refc));
end