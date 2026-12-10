function [C, timingfile, userdefined_trialholder] = cirrad_show10img_userloop(MLConfig, TrialRecord) %#ok<INUSL>
% CIRRAD_SHOW10IMG_USERLOOP  Circular / radial noise levels from one or more
% stimulus sets, 10 images per trial, every image shown `redundancy` times,
% all sets and levels mixed in random order.
%
% Timing file: stimulus_show10img.m (unchanged): fixation, then 10 images,
% each stim_time ON and `delay` OFF, reward after the 10th image. Its
% editable menu sets delay, stim_time, reward_duration, reward_interval and
% probabilities_drops.
%
% ---------------- HOW TO USE ----------------
% In MonkeyLogic, load THIS file as the conditions file. Edit SETTINGS below.
% set_dirs = {} opens folder dialogs when the task starts (pick one folder,
% then the next, ... and press Cancel when done).
%
% ---------------- ONE SET = ONE FOLDER ----------------
% Each folder holds one set: cir_0.png ... cir_K.png and rad_K.png ... rad_0.png
%   cir_0 = circular, no noise   ...   cir_K = rad_K = noisiest (same image)
%   ...   rad_0 = radial, no noise
% Level order in a set: cir_0, cir_1, ..., cir_K, rad_(K-1), ..., rad_0.
% cir_K and rad_K are ONE level, shown as cir_K (a warning is printed if the
% two files are not identical). If the folder has a levels csv (columns
% level, file; e.g. 'cir_4 / rad_4' for the middle), it is used instead.
% Files with the same name in different folders are different images: every
% image is loaded and saved with its full path and its set number.
%
% ---------------- THE ORDER ----------------
% Stimulus = one image of one set (e.g. set 2, cir_3). One "pass" = every
% stimulus of every set once, in random order. `redundancy` passes are put one
% after another and cut into trials of 10, so sets and levels are mixed inside
% trials and spread evenly over the session. With no_back_to_back = true, the
% same stimulus is never shown twice in a row. If the total is not a multiple
% of 10, the last trial is filled with images from one more pass (their
% grat_pass value is > redundancy). A failed trial (any error) is repeated with
% the same 10 images. The task stops by itself after the last trial is correct.
%
% ---------------- SAVED IN EVERY TRIAL (beh(t).UserVars, read with mlread) ----------------
%   stim_set        1 x 10  set number of each image (index into stim_set_dirs)
%   stim_level      1 x 10  level number within its set (1 = cir_0 ... last = rad_0)
%   stim_names      the 10 file names, separated by '|'        e.g. 'cir_2|rad_0|...'
%   stim_paths      the 10 FULL paths, separated by '|'        (unique for every image)
%   stim_set_names  the folder names of all sets, separated by '|'
%   stim_set_dirs   the full folder paths of all sets, separated by '|'
%   stim_set_levels the level list of each set: 'cir_0;cir_1;...;rad_0|cir_0;...' (one block per set)
%   grat_plan_trial, grat_attempt, grat_pass (1 x 10), grat_redundancy,
%   grat_plan_seed, grat_center, grat_img_size_deg, grat_pxperdeg
%   prob_stimulus   = 2..11 (images shown in the order of the TaskObjects)
% Example after mlread:
%   p = strsplit(beh(t).UserVars.stim_paths, '|');   % full path of each of the 10 images
% A copy of the whole plan is also saved as cirrad_plan_<date>.mat in the task folder.

C = [];
timingfile = 'stimulus_show10img.m';
userdefined_trialholder = '';

% MonkeyLogic calls the userloop once only to get the timing file name.
persistent timing_filename_returned
if isempty(timing_filename_returned)
    timing_filename_returned = true;
    return
end

%% ===================== SETTINGS (edit per session) =====================
main_folder = 'C:\Users\yvalib\AppData\Roaming\MathWorks\MATLAB Add-Ons\NIMHMonkeyLogic20x2E4@2.4.2\task\Behavior_MonkeyLogic\18_NED_MorphLevels';
set_dirs        = { ...                      % one folder per stimulus set; {} = choose in dialogs
    fullfile(main_folder, '261210_f_1507_walk_correlation_cirRad_n9'), ...
    fullfile(main_folder, '261210_e_1506_white_correlation_cirRad_n9'), ...
    fullfile(main_folder, '261210_d_1505_spectral_snr_cirRad_n9'), ...
    % fullfile(main_folder, '<second set folder>'), ...
    };
redundancy      = 10;            % presentations of every image of every set
fix_xy          = [0 0];         % fixation point (deg)
img_center      = [-3.0 -0.5];   % image centre (deg), on the RF
img_size_deg    = 6;             % image width = height (deg)
pxperdeg        = 36.039;        % must match MonkeyLogic's screen setting
no_back_to_back = true;          % never show the same image twice in a row
IMGS_PER_TRIAL  = 10;            % fixed by stimulus_show10img.m

%% ===================== PERSISTENT STATE =====================
persistent init_done sets stim plan plan_pass nTrials trial_ptr attempt n_logged seed

%% ===================== ONE-TIME INIT =====================
if isempty(init_done)
    % ---- 1) folders ----
    dirs = set_dirs;
    if isempty(dirs)
        dirs = {};
        while true
            d = uigetdir(pwd, sprintf('Folder of stimulus set %d (Cancel when done)', numel(dirs) + 1));
            if isequal(d, 0), break; end
            dirs{end+1} = d; %#ok<AGROW>
        end
    end
    if isempty(dirs), error('cirrad userloop: no stimulus folder chosen.'); end
    dirs = cellfun(@(d) char(strip(d, 'right', filesep)), dirs, 'UniformOutput', false);
    if numel(unique(lower(dirs))) < numel(dirs)
        error('cirrad userloop: the same folder is listed twice.');
    end

    % ---- 2) every set ----
    sets = struct('dir', {}, 'name', {}, 'file', {}, 'path', {}, 'source', {});
    for s = 1:numel(dirs)
        d = dirs{s};
        if ~isfolder(d), error('cirrad userloop: folder not found: %s', d); end
        if any(ismember(d, ',()|'))
            error(['cirrad userloop: the folder path contains a comma, parenthesis or |, which ' ...
                   'MonkeyLogic''s pic(...) or the saved lists cannot handle. Rename or move it:\n  %s'], d);
        end
        L = readLevels(d);
        [~, nm] = fileparts(d);
        sets(s).dir = d;  sets(s).name = nm;
        sets(s).file = L.file;  sets(s).path = L.path;  sets(s).source = L.source;
    end
    if numel(unique({sets.name})) < numel(sets)
        warning('cirrad userloop: two sets have the same folder name; use stim_set_dirs (full paths) to tell them apart.');
    end

    % ---- 3) list of all stimuli (set, level) ----
    stim = struct('set', [], 'level', [], 'name', {{}}, 'path', {{}});
    for s = 1:numel(sets)
        n = numel(sets(s).file);
        stim.set   = [stim.set,   s * ones(1, n)];
        stim.level = [stim.level, 1:n];
        stim.name  = [stim.name,  sets(s).file];
        stim.path  = [stim.path,  sets(s).path];
    end
    nStim = numel(stim.set);

    % ---- 4) random plan (new seed every session) ----
    rng('shuffle');
    r = rng;  seed = r.Seed;
    [plan, plan_pass] = makePlan(nStim, redundancy, IMGS_PER_TRIAL, no_back_to_back);
    nTrials   = size(plan, 1);
    trial_ptr = 1;
    attempt   = 1;
    n_logged  = numel(TrialRecord.TrialErrors);

    % ---- 5) report and save the plan ----
    for s = 1:numel(sets)
        fprintf('[cirrad] set %d  %s  (%d levels from %s): %s\n', s, sets(s).name, ...
            numel(sets(s).file), sets(s).source, strjoin(sets(s).file, ', '));
    end
    nExtra = nTrials*IMGS_PER_TRIAL - nStim*redundancy;
    fprintf('[cirrad] %d images x %d presentations -> %d trials of %d images', ...
        nStim, redundancy, nTrials, IMGS_PER_TRIAL);
    if nExtra > 0, fprintf(' (%d filler images in the last trial)', nExtra); end
    fprintf('\n');
    try
        plan_file = fullfile(pwd, sprintf('cirrad_plan_%s.mat', datestr(now, 'yymmdd_HHMMSS')));
        save(plan_file, 'plan', 'plan_pass', 'stim', 'sets', 'redundancy', 'seed', ...
            'img_center', 'img_size_deg', 'pxperdeg', 'fix_xy');
    catch err
        warning('cirrad userloop: could not save the plan file (%s).', err.message);
    end

    init_done = true;
end

%% ===================== RESULT OF THE PREVIOUS TRIAL =====================
% Correct (error 0): next planned trial. Any error: repeat the same 10 images.
ntr = numel(TrialRecord.TrialErrors);
if ntr > n_logged
    if TrialRecord.TrialErrors(end) == 0
        trial_ptr = trial_ptr + 1;
        attempt   = 1;
    else
        attempt = attempt + 1;
    end
    n_logged = ntr;
end
if trial_ptr > nTrials          % plan finished (the timing file has already stopped the task)
    trial_ptr = nTrials;
end

%% ===================== TaskObjects OF THIS TRIAL =====================
ids  = plan(trial_ptr, :);                      % stimulus numbers, in display order
w_px = img_size_deg * pxperdeg;
C = {sprintf('fix(%f,%f)', fix_xy(1), fix_xy(2))};
for k = 1:IMGS_PER_TRIAL
    C{end+1} = sprintf('pic(%s,%f,%f,%f,%f)', stim.path{ids(k)}, ...
        img_center(1), img_center(2), w_px, w_px); %#ok<AGROW>
end

% Values the timing file saves with bhv_variable (beh(t).UserVars after mlread)
setLevels = arrayfun(@(x) strjoin(x.file, ';'), sets, 'UniformOutput', false);
TrialRecord.User.grat_bhv_vars = { ...
    'stim_set',          stim.set(ids), ...
    'stim_level',        stim.level(ids), ...
    'stim_names',        strjoin(stim.name(ids), '|'), ...
    'stim_paths',        strjoin(stim.path(ids), '|'), ...
    'stim_set_names',    strjoin({sets.name}, '|'), ...
    'stim_set_dirs',     strjoin({sets.dir}, '|'), ...
    'stim_set_levels',   strjoin(setLevels, '|'), ...
    'grat_plan_trial',   trial_ptr, ...
    'grat_attempt',      attempt, ...
    'grat_pass',         plan_pass(trial_ptr, :), ...
    'grat_redundancy',   redundancy, ...
    'grat_plan_seed',    seed, ...
    'grat_center',       img_center, ...
    'grat_img_size_deg', img_size_deg, ...
    'grat_pxperdeg',     pxperdeg};
TrialRecord.User.grat_is_last_trial = (trial_ptr == nTrials);   % timing file stops after it
TrialRecord.User.grat_pxperdeg      = pxperdeg;                 % timing file checks the screen

TrialRecord.NextBlock     = 1;
TrialRecord.NextCondition = trial_ptr;                          % shown in MonkeyLogic's panel
end

% =====================================================================
function L = readLevels(d)
% Level list of one set: cir_0 ... cir_K, rad_(K-1) ... rad_0 (rad_K = cir_K).
% Uses a csv with columns level and file if the folder has exactly one.
    csvs = dir(fullfile(d, '*.csv'));
    alias = cell(0, 2);
    useCsv = false;
    if numel(csvs) == 1
        T = readtable(fullfile(d, csvs(1).name), 'TextType', 'char', 'Delimiter', ',');
        useCsv = all(ismember({'level', 'file'}, T.Properties.VariableNames));
    end
    if useCsv
        T = sortrows(T, 'level');
        files = cell(1, height(T));
        for i = 1:height(T)
            parts = strtrim(strsplit(T.file{i}, '/'));    % 'cir_4 / rad_4' -> 'cir_4'
            files{i} = parts{1};
            if numel(parts) > 1, alias(end+1, :) = parts(1:2); end %#ok<AGROW>
        end
        L.source = csvs(1).name;
    else
        Cf = dir(fullfile(d, 'cir_*.png'));
        Rf = dir(fullfile(d, 'rad_*.png'));
        if isempty(Cf) || isempty(Rf)
            error('cirrad userloop: no cir_*.png / rad_*.png in %s', d);
        end
        cn = cellfun(@(s) sscanf(s, 'cir_%d'), {Cf.name}, 'UniformOutput', false);
        rn = cellfun(@(s) sscanf(s, 'rad_%d'), {Rf.name}, 'UniformOutput', false);
        okC = ~cellfun(@isempty, cn) & cellfun(@(s) ~isempty(regexp(s, '^cir_\d+\.png$', 'once')), {Cf.name});
        okR = ~cellfun(@isempty, rn) & cellfun(@(s) ~isempty(regexp(s, '^rad_\d+\.png$', 'once')), {Rf.name});
        Cf = Cf(okC); Rf = Rf(okR); cn = [cn{okC}]; rn = [rn{okR}];
        [cn, i] = sort(cn);            Cf = Cf(i);
        [rn, j] = sort(rn, 'descend'); Rf = Rf(j);
        K = max(cn);
        if max(rn) ~= K
            warning('cirrad userloop: %s: highest cir level is %d but highest rad level is %d.', d, K, max(rn));
        end
        if any(rn == K), alias(end+1, :) = {sprintf('cir_%d', K), sprintf('rad_%d', K)}; end
        files = [regexprep({Cf.name}, '\.png$', ''), regexprep({Rf(rn ~= K).name}, '\.png$', '')];
        L.source = 'file names';
    end

    paths = cell(1, numel(files));
    for i = 1:numel(files)
        [~, nm, ext] = fileparts(files{i});
        if isempty(ext), ext = '.png'; end
        files{i} = nm;
        paths{i} = fullfile(d, [nm ext]);
        if ~isfile(paths{i}), error('cirrad userloop: image not found: %s', paths{i}); end
    end
    if numel(unique(files)) < numel(files)
        error('cirrad userloop: %s: the same image is listed twice.', d);
    end

    % the shared middle (cir_K = rad_K) should be the same image
    for a = 1:size(alias, 1)
        fa = fullfile(d, [alias{a, 1} '.png']);  fb = fullfile(d, [alias{a, 2} '.png']);
        if isfile(fa) && isfile(fb) && ~isequal(imread(fa), imread(fb))
            warning('cirrad userloop: %s: %s and %s are not identical; showing %s as the middle level.', ...
                d, alias{a, 1}, alias{a, 2}, alias{a, 1});
        end
    end
    L.file = files;
    L.path = paths;
end

function [plan, pass] = makePlan(nStim, R, perTrial, noRepeat)
% Passes of all stimuli in random order, one after another, cut into trials.
    nTrials = ceil(nStim * R / perTrial);
    seq = zeros(1, 0);  ps = zeros(1, 0);  p = 0;
    while numel(seq) < nTrials * perTrial
        p = p + 1;
        perm = randperm(nStim);
        if noRepeat && nStim > 1 && ~isempty(seq) && perm(1) == seq(end)
            perm([1 2]) = perm([2 1]);            % no stimulus twice in a row across passes
        end
        seq = [seq, perm];                         %#ok<AGROW>
        ps  = [ps, p * ones(1, nStim)];            %#ok<AGROW>
    end
    seq  = seq(1:nTrials * perTrial);
    ps   = ps(1:nTrials * perTrial);
    plan = reshape(seq, perTrial, nTrials).';      % row = trial, column = position
    pass = reshape(ps,  perTrial, nTrials).';
end
