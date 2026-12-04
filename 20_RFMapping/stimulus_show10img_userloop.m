function [taskobject, timingfile, trialholder] = stimulus_show10img_userloop(MLConfig, TrialRecord) %#ok<INUSL>
% STIMULUS_SHOW10IMG_USERLOOP  Gratings task with a random image order, built
% at run time. Replaces gratings_10stim.txt (txtMaker_gratings.m) and runs
% your timing file stimulus_show10img.m.
%
%   How the plan is built (once, at the first call):
%     * One PASS = every image in img_folder once (40 images). The images are
%       shuffled over the whole set, so the four old fixed groups of 10 are
%       gone: any image can be shown with any other image.
%     * A pass is cut into trials of img_per_trial images (40/10 = 4 trials).
%     * redundancy = number of passes (10 passes -> 40 trials). Every pass
%       contains all images, so every image is shown once per pass, early and
%       late in the session alike, and stopping early leaves the images
%       balanced (this is what removes the "early trials got the highest
%       firing rate" bias).
%     * balance_positions = true: besides the shuffle, each image is also
%       shown at every position inside the trial equally often (with 10
%       passes: exactly once at each of the 10 positions), so the larger
%       response to the first image after fixation is spread evenly.
%       false = plain shuffle of every pass.
%
%   During the session:
%     * A trial that ends with TrialError ~= 0 is repeated (same images, same
%       order) until the monkey completes it. The task stops after the last
%       planned trial has been completed correctly (the timing file calls
%       escape_screen).
%     * Turn OFF MonkeyLogic's own "repeat error trials" option.
%
%   Saved in the .bhv2 for every trial (bhv_variable in stimulus_show10img.m,
%   read back as beh(t).UserVars.<name>):
%       grat_image_ids   the ids of the images in presentation order
%                        (index in the alphabetically sorted file list of
%                        img_folder)
%       grat_pass, grat_plan_trial, grat_attempt, grat_redundancy,
%       grat_plan_seed, grat_balanced, grat_center, grat_img_size_deg,
%       grat_pxperdeg
%   The images themselves are also in beh(t).TaskObject (in presentation
%   order), so the analysis can read the file names from there.
%
%   Load this file in MonkeyLogic the same way as stimulus_show20img_userloop.m.

    % =====================================================================
    % SETTINGS - edit here
    % =====================================================================
    % folder(s) with the PNG files: the first one that exists and has images is used
    img_folder        = { ...
        fullfile(fileparts(mfilename('fullpath')), 'gratings'), ...   % 'gratings' next to this file
        'C:\Users\labuser\AppData\Roaming\MathWorks\MATLAB Add-Ons\Apps\NIMHMonkeyLogic22\task\Behavior_MonkeyLogic\16_XDream\gratings', ...
        '\\backup7\Younes2\All_visualStimuli\16_XDream\gratings'};   % network: slow, better to copy the images to the task PC
    img_pattern       = '*.png';       % every file matching this is one stimulus
    redundancy        = 10;            % presentations of each image (passes)
    img_per_trial     = 10;            % images shown in one trial
    balance_positions = true;          % every image at every position equally often
    rf_center         = [-3.0 -0.5];   % [x y] deg, center of the images
    fix_pos           = [0 0];         % [x y] deg, fixation point
    img_size_deg      = [5 5];         % [w h] deg
    pxperdeg          = 36.039;        % pixels per degree of your setup
    timingfile        = 'stimulus_show10img';   % timing file that runs each trial
    % =====================================================================

    % MonkeyLogic reads the timing file with fileread: it needs the extension
    tf = which([timingfile '.m']);
    if isempty(tf), tf = [timingfile '.m']; end
    timingfile = tf;

    trialrecord = TrialRecord;     % same handle object, lower-case name used below
    trialholder = [];              % not used here

    if ~isstruct(trialrecord.User), trialrecord.User = struct(); end

    % ---------- build the plan once ----------
    if ~isfield(trialrecord.User, 'grat_plan')
        if ischar(img_folder), img_folder = {img_folder}; end
        d = []; used = '';
        for k = 1:numel(img_folder)
            if exist(img_folder{k}, 'dir')
                dk = dir(fullfile(img_folder{k}, img_pattern));
                if ~isempty(dk), d = dk; used = img_folder{k}; break; end
            end
        end
        if isempty(d)
            error('stimulus_show10img_userloop:noImages', ...
                ['No %s files found in any of the img_folder paths:\n  %s\n' ...
                 'Put the gratings PNG files in one of them, or edit img_folder at the top of the userloop.'], ...
                img_pattern, strjoin(img_folder, '\n  '));
        end
        img_folder = used;
        names = sort({d.name});
        plan = makePlan(names, img_folder, redundancy, img_per_trial, balance_positions);
        trialrecord.User.grat_plan = plan;
        fprintf(['[gratings] plan ready: %d images, %d trials x %d images (%d passes), ' ...
                 'seed %d\n'], numel(names), plan.nTrials, img_per_trial, redundancy, plan.seed);
    end
    plan = trialrecord.User.grat_plan;

    % ---------- outcome of the previous trial ----------
    % Only act when a new trial has finished since the last call, so calling
    % this function twice for the same trial does not skip anything.
    n_done = numel(trialrecord.TrialErrors);
    if n_done > plan.n_resolved
        if trialrecord.TrialErrors(end) == 0
            plan.cur = plan.cur + 1;                      % correct: next trial
        else
            plan.n_failed(plan.cur) = plan.n_failed(plan.cur) + 1;   % repeat it
        end
        plan.n_resolved = n_done;
    end

    % safety: if called after the last trial was completed, show it again
    % (the timing file normally ends the task before this can happen)
    if plan.cur > plan.nTrials
        plan.cur = plan.nTrials;
        fprintf('[gratings] all planned trials are complete.\n');
    end

    % ---------- the trial to run ----------
    cur = plan.cur;
    ids = plan.ids(cur, :);
    attempt = plan.n_failed(cur) + 1;

    img_px = img_size_deg * pxperdeg;          % pic() sizes are in pixels
    taskobject = cell(1, 1 + img_per_trial);
    taskobject{1} = sprintf('fix(%.2f,%.2f)', fix_pos(1), fix_pos(2));
    for k = 1:img_per_trial
        taskobject{k+1} = sprintf('pic(%s,%.2f,%.2f,%.2f,%.2f)', ...
            fullfile(plan.folder, plan.names{ids(k)}), ...
            rf_center(1), rf_center(2), img_px(1), img_px(2));
    end

    % ---------- what the timing file will save with bhv_variable ----------
    trialrecord.User.grat_bhv_vars = { ...
        'grat_image_ids',    ids, ...
        'grat_pass',         plan.pass(cur), ...
        'grat_plan_trial',   cur, ...
        'grat_attempt',      attempt, ...
        'grat_redundancy',   redundancy, ...
        'grat_plan_seed',    plan.seed, ...
        'grat_balanced',     double(plan.balanced), ...
        'grat_center',       rf_center, ...
        'grat_img_size_deg', img_size_deg, ...
        'grat_pxperdeg',     pxperdeg};
    trialrecord.User.grat_pxperdeg      = pxperdeg;
    trialrecord.User.grat_plan_trial    = cur;
    trialrecord.User.grat_is_last_trial = (cur == plan.nTrials);

    trialrecord.User.grat_plan = plan;
    fprintf('[gratings] trial %d/%d (pass %d/%d), attempt %d\n', ...
        cur, plan.nTrials, plan.pass(cur), redundancy, attempt);
end

% =========================================================================
function plan = makePlan(names, folder, redundancy, img_per_trial, balance)
% Rows of plan.ids = trials, columns = presentation order inside the trial.
    N = numel(names);
    if mod(N, img_per_trial) ~= 0
        error('stimulus_show10img_userloop:plan', ...
            '%d images are not divisible by img_per_trial = %d.', N, img_per_trial);
    end
    G = N / img_per_trial;                       % trials per pass

    % own random stream: does not touch the global stream used elsewhere,
    % and the seed is saved with every trial so the plan can be reproduced
    seed = mod(floor(now * 86400 * 1000), 2^31 - 1);
    s = RandStream('mt19937ar', 'Seed', seed);

    ids = zeros(redundancy * G, img_per_trial);
    if balance
        % The images are split into img_per_trial groups of G images. In pass r,
        % group g is shown at position mod(g-1+shift_r, img_per_trial)+1, one
        % image of the group in each of the G trials. The shifts of
        % img_per_trial consecutive passes are a random permutation of
        % 0..img_per_trial-1, so over those passes every image visits every
        % position once.
        shifts = zeros(1, redundancy);
        k = 0;
        while k < redundancy
            p = randperm(s, img_per_trial) - 1;
            n = min(img_per_trial, redundancy - k);
            shifts(k+1:k+n) = p(1:n);
            k = k + n;
        end
        grp = reshape(randperm(s, N), G, img_per_trial);   % column g = group g
        for r = 1:redundancy
            trials = zeros(G, img_per_trial);
            for g = 1:img_per_trial
                pos = mod(g - 1 + shifts(r), img_per_trial) + 1;
                trials(:, pos) = grp(randperm(s, G), g);
            end
            ids((r-1)*G + (1:G), :) = trials;
        end
    else
        for r = 1:redundancy
            perm = randperm(s, N);
            ids((r-1)*G + (1:G), :) = reshape(perm, img_per_trial, G).';
        end
    end

    plan = struct();
    plan.ids        = ids;
    plan.pass       = repelem(1:redundancy, G);
    plan.nTrials    = size(ids, 1);
    plan.cur        = 1;                         % plan trial to run now
    plan.n_resolved = 0;                         % finished trials already processed
    plan.n_failed   = zeros(1, plan.nTrials);    % failed attempts per plan trial
    plan.seed       = seed;
    plan.names      = names;
    plan.folder     = folder;
    plan.balanced   = balance;
end
