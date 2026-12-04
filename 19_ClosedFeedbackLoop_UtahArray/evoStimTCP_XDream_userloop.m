function [C,timingfile,userdefined_trialholder] = evoStimTCP_XDream_userloop(MLConfig,TrialRecord)
% evoStimTCP_userloop  (FR-driven scoring version)
% - 4 conditions per block; each trial shows 10 images of that condition.
% - Scores per block are derived from RHX FR server (32×N matrix), not AlexNet.
% - We only use FRs from trials with error==0 (successful) and map each success trial's FR
%   to its 10 images. Trials with errors 3 or 4 still send TTLs (contribute to N)
%   but are ignored when forming the 40-length score vector (except for alignment).
% - AlexNet code is preserved but commented out.

% ---- outputs ----
C = [];
timingfile = 'evoStimTCP.m';
userdefined_trialholder = '';

% ---- ML calls userloop twice before Trial 1; return early the first time ----
persistent timing_filename_returned
if isempty(timing_filename_returned)
    timing_filename_returned = true;
    return
end

% ============== Visual stimulus properties ==============
fix = [0 0];
img_loc = [-5.0 -1.5];
pxperdeg = 36.039;
img_size = [9 9]*pxperdeg;

% =================== Design constants ===================
IMGS_PER_BLOCK = 40;                 % 4 conditions × 10 images
NatIMGS_PER_BLOCK = 10;
IMGS_PER_COND  = 10;
N_COND         = IMGS_PER_BLOCK/IMGS_PER_COND + NatIMGS_PER_BLOCK/IMGS_PER_COND;  % 4 + 1 = 5 % 8 + 2 = 10
MAX_BLOCKS     = 60;


% Variables written to session_all.mat (after every block and at the end)
SESSION_VARS = {'codes_all','scores_all','generations','names_all','img_type_all', ...
    'img_traj','FR_all','sigma_hist','fr_chan_exc','fr_chan_inh'};

TrialRecord.User.N_COND = N_COND;
TrialRecord.User.IMGS_PER_COND = IMGS_PER_COND;

% ===== FR SERVER (client) =====
fr_server_ip   = '10.68.15.181';
fr_server_port = 6010;              % matches your server

% ===== Select channels for closed-loop feedback =====
fr_chan_exc = {'A23'};
fr_chan_inh = {};

% Combine selected channels
fr_selected_ch = [fr_chan_exc, fr_chan_inh];

% Sort channels by port (A, B, C, D), then channel number
port_num = zeros(1, numel(fr_selected_ch));
chan_num = zeros(1, numel(fr_selected_ch));

for k = 1:numel(fr_selected_ch)
    ch = upper(fr_selected_ch{k});
    port_num(k) = double(ch(1)) - double('A');
    chan_num(k) = str2double(ch(2:end));
end

[~, sort_idx] = sortrows([port_num(:), chan_num(:)], [1 2]);

fr_server_ch = fr_selected_ch(sort_idx);

% Find row indices for excitation and inhibition
fr_rows_exc = find(ismember(fr_server_ch, fr_chan_exc));
fr_rows_inh = find(ismember(fr_server_ch, fr_chan_inh));

% Number of channels expected from server
NCH = numel(fr_server_ch);

% Save information
TrialRecord.User.NCH = NCH;
TrialRecord.User.fr_chan_exc = fr_chan_exc;
TrialRecord.User.fr_chan_inh = fr_chan_inh;
TrialRecord.User.fr_server_ch = fr_server_ch;

persistent printChannels
if isempty(printChannels)
    fprintf('Expected FR channels (%d): %s\n', ...
        NCH, strjoin(fr_server_ch, ', '));
    
    fprintf('Excitation rows: %s\n', mat2str(fr_rows_exc));
    fprintf('Inhibition rows: %s\n', mat2str(fr_rows_inh));
    printChannels = 1;
end



% ===== AlexNet (kept for reference; now commented) =====
% alex_layer         = 'fc6';
% alex_iChan         = 2;
% alex_iChan_inh     = 2;

% =================== Persistent state ===================
persistent init_done
persistent G net optim
persistent codes_block                      % [40 x 4096] codes that produced CURRENT block
persistent block_image_names                % [40 x 1] relative paths for CURRENT block
persistent block_cond_names                 % [4 x 10]  names grouped by condition
persistent block_show_idx                   % [5 x 10] image shown in trial c, position k
persistent cond_order cond_ptr              % randomized order and pointer within block
persistent current_block_idx                % 1..MAX_BLOCKS
persistent use_names_firstblock             % true if block 1 used S.NAMES
persistent OUT_DIR OUT_DIR_REL
persistent codes_all scores_all generations img_traj names_all
persistent img_type_all FR_all sigma_hist
persistent nat_names_block_in

% ----- trial-level bookkeeping within CURRENT block -----
persistent block_trial_log                  % struct array with fields: cond_idx, err_code, had_ttl
persistent ttl_trial_positions              % positions (within block_trial_log) for TTL trials, in order
persistent last_logged_trial_count          % how many trials we have logged so far (to detect new one)
persistent last_returned_cond_idx           % cond_idx we returned in the previous call (to log on next call)

% =================== One-time init ===================
if isempty(init_done)
    % --- Create timestamped output folder ---
    stamp_folder = [datestr(now,'yymmdd_HHMMSS') '__evol_stimuli'];
    OUT_DIR = fullfile(pwd, stamp_folder);
    if ~exist(OUT_DIR,'dir'), mkdir(OUT_DIR); end
    OUT_DIR_REL = stamp_folder;

    % --- Load generator / model (optional NAMES-only ok) ---
    G   = FC6Generator('matlabGANfc6.mat');
       % net = alexnet();
    
    opts   = struct('init_sigma',3.0,'popsize',IMGS_PER_BLOCK);
    optim  = CMAES_simple(4096, [], opts);
    

    % --- Seed codes / names (prefer images.mat) ---
    codes_block = [];
    use_names_firstblock = false;

    if exist(fullfile(pwd,'images.mat'),'file')
        S_nat = load(fullfile(pwd,'natural_images.mat'));
        S = load(fullfile(pwd,'images.mat'));
        % block 1 from NAMES if available
        if isfield(S,'NAMES') && iscell(S.NAMES) && numel(S.NAMES) >= IMGS_PER_BLOCK
            idx_names      = 1:IMGS_PER_BLOCK;
            names_block_in = S.NAMES(idx_names);
            idx_nat_names  = 1:NatIMGS_PER_BLOCK;
            nat_names_block_in = S_nat.NAMES(idx_nat_names);

            [block_image_names, block_cond_names] = build_block_from_names([names_block_in; nat_names_block_in], OUT_DIR, OUT_DIR_REL, N_COND, IMGS_PER_COND, 1);
            % random display plan: 50 images mixed over the 5 trials and positions
            block_show_idx   = reshape(randperm(N_COND*IMGS_PER_COND), IMGS_PER_COND, N_COND).';
            block_cond_names = block_image_names(block_show_idx);   % 5 x 10, what each trial shows

            use_names_firstblock = true;
            % === tie codes_block to the EXACT rows that fed names_block_in ===
            codes_mat = [];
            if isfield(S,'codes'), codes_mat = S.codes; end       % your generator saved 'codes'
            codes_block = double(codes_mat(idx_names,:));   % <-- first 40 rows aligned to NAMES
            %disp(size(codes_block))
            
        end
        
    end


    % --- Schedule & counters ---
    cond_order = 1:N_COND; %randperm(N_COND);
    cond_ptr   = 1;
    current_block_idx = 1;

    % --- logs across blocks ---
    codes_all = [];
    scores_all = [];
    generations = [];
    img_traj = cell(MAX_BLOCKS,1);
    names_all = {};
    img_type_all = [];
    FR_all     = cell(MAX_BLOCKS, 1);
    sigma_hist = nan(MAX_BLOCKS, 1);
    sigma_hist(1) = optim.sigma;

    % --- per-block bookkeeping init ---
    block_trial_log = struct('cond_idx', {}, 'err_code', {}, 'had_ttl', {}, 'ttl_count', {});
    ttl_trial_positions = [];
    last_logged_trial_count = 0;
    last_returned_cond_idx = []; % we will set it when we output C below

    % representative for block 1
    img_traj{1} = block_repr_image(G, codes_block, block_image_names(1:IMGS_PER_BLOCK));

    settings = struct();
    settings.generator         = 'FC6 (XDream)';
    settings.init_sigma        = 3.0;
    settings.fix               = fix;
    settings.img_loc           = img_loc;
    settings.img_size          = img_size;
    settings.IMGS_PER_BLOCK    = IMGS_PER_BLOCK;
    settings.NatIMGS_PER_BLOCK = NatIMGS_PER_BLOCK;
    settings.IMGS_PER_COND     = IMGS_PER_COND;
    settings.N_COND            = N_COND;
    settings.MAX_BLOCKS        = MAX_BLOCKS;
    settings.fr_server_ip      = fr_server_ip;
    settings.fr_server_port    = fr_server_port;
    settings.NCH               = NCH;
    settings.fr_chan_exc       = fr_chan_exc;
    settings.fr_chan_inh       = fr_chan_inh;
    settings.fr_server_ch      = fr_server_ch;
    settings.fr_rows_exc       = fr_rows_exc;
    settings.fr_rows_inh       = fr_rows_inh;
    save(fullfile(OUT_DIR, 'settings.mat'), 'settings');


    init_done = true;
end

% % ===== EARLY QUIT (user pressed Stop/Q) =====
% if isfield(TrialRecord,'Quit') && TrialRecord.Quit
%     % Tell FR server to end (use your same code path; fix var name!)
%     t_socket = [];
%     if isempty(t_socket) || ~isvalid(t_socket)
%         t_socket = tcpclient(fr_server_ip, fr_server_port, "Timeout", 5);
%         configureTerminator(t_socket, "LF");
%     end
%     writeline(t_socket, "End_Task");  % <— was 't' before; use t_socket
% 
%     % Save what you have so far
%     try, save(fullfile(OUT_DIR_REL,'codes_all.mat'),   'codes_all','-v7.3');   end
%     try, save(fullfile(OUT_DIR_REL,'scores_all.mat'),  'scores_all','-v7.3');  end
%     try, save(fullfile(OUT_DIR_REL,'generations.mat'), 'generations','-v7.3'); end
%     try, save(fullfile(OUT_DIR_REL,'img_traj.mat'),    'img_traj','-v7.3');    end
%     try, save(fullfile(OUT_DIR_REL,'names_all.mat'),   'names_all','-v7.3');   end
% 
%     try
%         figure; montage(img_traj(~cellfun(@isempty,img_traj))); title('Block representatives');
%         xlabel('Generation'); ylabel('activation');
%     catch, end
%     try
%         figure; scatter(generations, scores_all); xlabel('Generation'); ylabel('FR score'); title('Scores by block');
%     catch, end
% 
%     C = {sprintf('fix(%d,%d)', fix(1), fix(2))};   % graceful end
%     TrialRecord.NextBlock = -1;  %#ok<NASGU>
%     TrialRecord.NextCondition = 1; %#ok<NASGU>
%     return
% end

% ===== EARLY QUIT (user pressed Stop/Q) =====
quit_now = (isprop(TrialRecord,'Quit') || isfield(TrialRecord,'Quit')) && TrialRecord.Quit;
if quit_now
    send_FR_end_task(fr_server_ip, fr_server_port);
    save(fullfile(OUT_DIR, 'session_all.mat'), SESSION_VARS{:});
    plot_session_summary(img_traj, generations, scores_all, img_type_all, OUT_DIR);
    C = {sprintf('fix(%d,%d)', fix(1), fix(2))};
    TrialRecord.NextBlock = -1;
    TrialRecord.NextCondition = 1;
    return
end


% =================== LOG the PREVIOUS trial (if any new) ===================
% MonkeyLogic increments TrialRecord.TrialErrors after a trial finishes.
ntr_done = numel(TrialRecord.TrialErrors);
if ntr_done > last_logged_trial_count
    % there might be >1 new (rare); handle all new ones
    for tr = (last_logged_trial_count+1) : ntr_done
        err_code = TrialRecord.TrialErrors(tr);
        
        % We rely on last_returned_cond_idx from the moment we prepared that trial
        if isempty(last_returned_cond_idx)
            % should not happen after first actual trial, but guard anyway
            this_cond = cond_order( min(cond_ptr, N_COND) );
        else
            this_cond = last_returned_cond_idx;
        end
        had_ttl = ismember(err_code, [0 3 4]);

        block_trial_log(end+1).cond_idx = this_cond; %#ok<SAGROW>
        block_trial_log(end  ).err_code = err_code;
        block_trial_log(end  ).had_ttl  = had_ttl;

        if had_ttl
            ttl_trial_positions(end+1) = numel(block_trial_log); %#ok<SAGROW>
        end

        ttl_count = double(TrialRecord.User.num_TTL);
        %disp(ttl_count)
        block_trial_log(end).ttl_count = ttl_count;


    end
    last_logged_trial_count = ntr_done;
end

% =================== POINTER UPDATE (based on previous trial) ===================
if ~isempty(TrialRecord.TrialErrors)
    if TrialRecord.TrialErrors(end) == 0
        cond_ptr = cond_ptr + 1;  % advance on success
    else
        % stay on same condition on non-zero error
    end
end

% =================== BLOCK WRAP ===================
if cond_ptr > N_COND
    % --- 1) Pull FR matrix for this block from server ---
    [FR, rows, cols] = pull_FR_matrix(fr_server_ip, fr_server_port);
    
    % ---- Align FR columns to TTLs using per-trial ttl_count ----
    % Build a 1D vector whose length is the total # of TTLs observed in the block.
    % Each entry is the trial error code for the TTL at that time.
    err_per_ttl       = [];   % e.g., [0 0 0 ... 3 3 3 ... 0 0 ...]
    cond_idx_per_ttl  = [];   % parallel vector telling which condition each TTL came from
    for k = 1:numel(block_trial_log)
        if block_trial_log(k).had_ttl
            n = double(block_trial_log(k).ttl_count);
            if n > 0
                err_per_ttl      = [err_per_ttl,      repmat(block_trial_log(k).err_code, 1, n)]; %#ok<AGROW>
                cond_idx_per_ttl = [cond_idx_per_ttl, repmat(block_trial_log(k).cond_idx, 1, n)]; %#ok<AGROW>
            end
        end
    end

    % Sanity checks (rows, columns)
    if rows ~= NCH %32
        %error('FR rows=%d (expected 32).', rows);
        error('FR rows=%d (expected %d).', rows, NCH);
    end
    if numel(err_per_ttl) ~= cols
        error('Mismatch: FR cols=%d but per-TTL error vector has length %d.', cols, numel(err_per_ttl));
    end

    % Keep only TTLs from successful trials (error==0)
    keep_mask    = (err_per_ttl == 0);
    %disp('keep_mask')
    %disp(keep_mask)
    %FR_ok        = FR(1:32, keep_mask);           % 32 x (#TTL from successful trials)
    FR_ok        = FR(:, keep_mask);          % NCH x (#TTL from successful trials)
    cond_ok      = cond_idx_per_ttl(keep_mask);   % 1 x (#TTL from successful trials)

    % Expectation (complete block): 4 successful trials × 10 TTL each = 40 kept TTLs
    n_ok = size(FR_ok, 2);
    if n_ok ~= (IMGS_PER_BLOCK+NatIMGS_PER_BLOCK)
        error('Expected %d TTLs from successful trials, but got %d. Proceeding with available TTLs.', (IMGS_PER_BLOCK+NatIMGS_PER_BLOCK), n_ok);
    end

    % --- kept TTLs -> images ---
    % Each condition c has exactly one successful trial; its 10 kept TTLs are in
    % display order, and position k showed image block_show_idx(c,k).
    FR_img = nan(size(FR_ok, 1), IMGS_PER_BLOCK + NatIMGS_PER_BLOCK);
    for c = 1:N_COND
        idx = find(cond_ok == c);
        if numel(idx) ~= IMGS_PER_COND
            error('Condition %d has %d TTLs from successful trials (expected %d).', ...
                c, numel(idx), IMGS_PER_COND);
        end
        FR_img(:, block_show_idx(c, :)) = FR_ok(:, idx);
    end
    FR_ok = FR_img;   % column j = image j: 1-40 = codes rows 1-40, 41-50 = natural images

    % --- 3) Build 40-length score vector from the kept TTLs ---
    % We assume each successful trial for a condition yields exactly 10 TTLs,
    % in the order the 10 images were shown for that condition.
    %scores = nan(IMGS_PER_BLOCK, 1);

    % % Which FR row to use
    % fr_row_exc = fr_chan_exc + 1;
    % fr_row_inh = fr_chan_inh + 1;
    % % fr_row_exc = max(1, min(32, fr_row_exc)); % make sure it is in the boundry
    % if fr_row_exc<1 || 32<fr_row_exc
    %     scores_exc = zeros(size(FR_ok(1, :)));
    % else
    %     scores_exc = FR_ok(fr_row_exc, :); % all scores, the first 40 are generated image, the last 20 are control images
    %     %scores_exc = FR_ok(fr_row_exc, :)+FR_ok(fr_row_exc-1, :)+FR_ok(fr_row_exc+1, :); % all scores, the first 40 are generated image, the last 20 are control images
    % end
    % if fr_row_inh<1 || 32<fr_row_inh
    %     scores_inh = zeros(size(FR_ok(1, :)));
    % else
    %     scores_inh = FR_ok(fr_row_inh, :); % all scores, the first 40 are generated image, the last 20 are control images
    % end
    % %scores = FR_ok(fr_row_exc, :); % all scores, the first 40 are generated image, the last 20 are control images
    % scores = scores_exc - scores_inh;

    % % ===== for 96 channels =====
    % % Channel indices are 0-based; -1 (or any negative) means "none"
    % fr_rows_exc = fr_chan_exc(fr_chan_exc >= 0) + 1;
    % fr_rows_inh = fr_chan_inh(fr_chan_inh >= 0) + 1;
    % if any(fr_rows_exc > NCH) || any(fr_rows_inh > NCH)
    %     error('fr_chan index out of range: must be 0..%d (or -1 for none).', NCH-1);
    % end
    % 
    % if isempty(fr_rows_exc)
    %     scores_exc = zeros(1, size(FR_ok,2));
    % else
    %     scores_exc = mean(FR_ok(fr_rows_exc, :), 1);   % mean over chosen channels (Hz)
    % end
    % if isempty(fr_rows_inh)
    %     scores_inh = zeros(1, size(FR_ok,2));
    % else
    %     scores_inh = mean(FR_ok(fr_rows_inh, :), 1);
    % end
    % scores = scores_exc - scores_inh;


    % ===== Excitation =====
    if isempty(fr_rows_exc)
        scores_exc = zeros(1, size(FR_ok, 2));
    else
        scores_exc = mean(FR_ok(fr_rows_exc, :), 1);
    end
    
    % ===== Inhibition =====
    if isempty(fr_rows_inh)
        scores_inh = zeros(1, size(FR_ok, 2));
    else
        scores_inh = mean(FR_ok(fr_rows_inh, :), 1);
    end
    
    % ===== Final score =====
    scores = scores_exc - scores_inh;




    %scores_ctrl = FR_ok(fr_row_exc, IMGS_PER_BLOCK+1:end); 

    % --- (AlexNet scoring kept for reference; disabled) ---
    % imgs = []; acts_fc6 = [];
    % if ~isempty(net)
    %     imgs = read_block_images(block_image_names, 227, 227); % helper could read/resize
    %     acts_fc6 = zeros(IMGS_PER_BLOCK, 4096, 'single');
    %     for i = 1:IMGS_PER_BLOCK
    %         a = activations(net, imgs(:,:,:,i), alex_layer);
    %         acts_fc6(i,:) = single(squeeze(a))';
    %     end
    %     scores = acts_fc6(:,alex_iChan) - acts_fc6(:,alex_iChan_inh);
    % end

    % --- 4) Log CURRENT block (codes/names/scores/generation) ---
    codes_for_log = codes_block;
    % disp(scores(:))
    % disp(scores_exc(:))
    % disp(scores_inh(:))

    codes_all   = [codes_all;  codes_for_log];
    scores_all  = [scores_all; scores(:) scores_exc(:) scores_inh(:)];
    generations = [generations; ones((IMGS_PER_BLOCK+NatIMGS_PER_BLOCK),1)*current_block_idx];
    names_all   = [names_all;  block_image_names(:)];
    img_type_all = [img_type_all; [zeros(IMGS_PER_BLOCK,1); ones(NatIMGS_PER_BLOCK,1)]];
    FR_all{current_block_idx} = FR;

    % ---- save everything about this block ----
    blockData = struct();
    blockData.block_idx        = current_block_idx;
    blockData.codes            = codes_block;           % 40 x 4096 FC6 codes
    blockData.image_names      = block_image_names;     % 50 x 1
    blockData.scores           = scores;                % 1 x 50 (exc - inh)
    blockData.scores_exc       = scores_exc;
    blockData.scores_inh       = scores_inh;
    blockData.FR_img           = FR_ok;                 % NCH x 50
    blockData.FR_raw           = FR;                    % NCH x nTTL, as received
    blockData.err_per_ttl      = err_per_ttl;
    blockData.cond_idx_per_ttl = cond_idx_per_ttl;
    blockData.keep_mask        = keep_mask;
    blockData.trial_log        = block_trial_log;
    blockData.show_idx         = block_show_idx;        % 5 x 10, image shown in trial c, position k
    blockData.fr_chan_exc      = fr_chan_exc;
    blockData.fr_chan_inh      = fr_chan_inh;
    blockData.sigma            = sigma_hist(current_block_idx);
    save(fullfile(OUT_DIR, sprintf('blk%03d_data.mat', current_block_idx)), '-struct', 'blockData');
    save(fullfile(OUT_DIR, 'session_all.mat'), SESSION_VARS{:});

    TrialRecord.User.scores_all = scores_all;
    TrialRecord.User.generations = generations;

    % --- 5) End experiment? ---

    % if current_block_idx >= MAX_BLOCKS 
    % 
    %     t_socket = [];
    %     if isempty(t_socket) || ~isvalid(t_socket)
    %         t_socket = tcpclient(fr_server_ip, fr_server_port, "Timeout", 5);
    %         configureTerminator(t_socket, "LF");
    %         fprintf("Connected to %s:%d\n", fr_server_ip, fr_server_port);
    %     end
    %     % ask the server to end
    %     writeline(t_socket, "End_Task");
    % 
    %     % Save & finish (no next block generation)
    %     try, save(fullfile(OUT_DIR_REL,'codes_all.mat'),      'codes_all',      '-v7.3'); end
    %     try, save(fullfile(OUT_DIR_REL,'scores_all.mat'),     'scores_all',     '-v7.3'); end
    %     try, save(fullfile(OUT_DIR_REL,'generations.mat'),    'generations',    '-v7.3'); end
    %     try, save(fullfile(OUT_DIR_REL,'img_traj.mat'),       'img_traj',       '-v7.3'); end
    %     try, save(fullfile(OUT_DIR_REL,'names_all.mat'),      'names_all',      '-v7.3'); end
    % 
    %     try
    %         figure; montage(img_traj(~cellfun(@isempty,img_traj))); title('Block representatives');
    %         xlabel('Generation'); ylabel('activation');
    %     catch, end
    %     try
    %         figure; scatter(generations, scores_all); xlabel('Generation'); ylabel('FR score'); title('Scores by block');
    %         legend('scores', 'scores exc', 'scores inh')
    %     catch, end
    % 
    %     C = {sprintf('fix(%d,%d)', fix(1), fix(2))};   % graceful end
    %     TrialRecord.NextBlock = -1;  %#ok<NASGU>
    %     TrialRecord.NextCondition = 1; %#ok<NASGU>
    %     return
    % end
    if current_block_idx >= MAX_BLOCKS
        save(fullfile(OUT_DIR, 'session_all.mat'), SESSION_VARS{:});
        send_FR_end_task(fr_server_ip, fr_server_port);
        plot_session_summary(img_traj, generations, scores_all, img_type_all, OUT_DIR);

        C = {sprintf('fix(%d,%d)', fix(1), fix(2))};   % graceful end
        TrialRecord.NextBlock = -1;  %#ok<NASGU>
        TrialRecord.NextCondition = 1; %#ok<NASGU>
        return
    end

    % --- 6) Evolve to NEXT block using the FR scores we just computed ---
    next_block_idx = current_block_idx + 1;

    scores = scores';
    %disp('------scores---------')
    %disp((scores)')
    % disp('-----codes_block ------')
    % disp(size(codes_block))
    
    [codes_new, ~, ~] = optim.doScoring(codes_block, scores(1:IMGS_PER_BLOCK), true);
    codes_block = codes_new;
    sigma_hist(next_block_idx) = optim.sigma;



    % --- 7) Render NEXT block images (or reuse if no generator) ---
    [block_image_names, block_cond_names] = build_block_images(G, codes_block, OUT_DIR, OUT_DIR_REL, N_COND, IMGS_PER_COND, next_block_idx, nat_names_block_in);
    block_show_idx   = reshape(randperm(N_COND*IMGS_PER_COND), IMGS_PER_COND, N_COND).';
    block_cond_names = block_image_names(block_show_idx);

    % --- 8) Representative for NEXT block ---
    img_traj{next_block_idx} = block_repr_image(G, codes_block, block_image_names(1:IMGS_PER_BLOCK));

    % --- 9) Reset per-block bookkeeping & scheduling ---
    current_block_idx = next_block_idx;
    cond_order = 1:N_COND; %randperm(N_COND);
    cond_ptr   = 1;

    %block_trial_log = struct('cond_idx', {}, 'err_code', {}, 'had_ttl', {});
    block_trial_log = struct('cond_idx', {}, 'err_code', {}, 'had_ttl', {}, 'ttl_count', {});
    ttl_trial_positions = [];
    last_logged_trial_count = numel(TrialRecord.TrialErrors);  % synced up
    last_returned_cond_idx = [];  % will be set below when we output C
end

% =================== Pick current condition and return TaskObjects ===================
%cond_ptr = min(max(cond_ptr,1), N_COND);
cond_idx   = cond_order(cond_ptr);            % 1..4
names_cond = block_cond_names(cond_idx, :);   % 1×10 filenames

% TaskObjects: #1 is fixation, then the 10 images for this condition
C = { sprintf('fix(%d,%d)', fix(1), fix(2)) };
for k = 1:IMGS_PER_COND
    C{end+1} = sprintf('pic(%s,%f,%f,%f,%f)', names_cond{k}, img_loc(1), img_loc(2), img_size(1), img_size(2)); %#ok<AGROW>
    %disp(sprintf('%d: pic(%s)', k, names_cond{k}));
    % ... fixation (#1) + 10 pics (#2..#11)
    %C{end+1} = 'ttl(1)';   % <-- adds TTL on digital port 1 as TaskObject #12
end

% Remember which condition we scheduled THIS trial with (to log on next call)
last_returned_cond_idx = cond_idx;

% Informational (for UI)
TrialRecord.NextBlock     = current_block_idx;
TrialRecord.NextCondition = cond_idx;

% Update information regarding plotting function
TrialRecord.User.scores_all = scores_all;
TrialRecord.User.generations = generations;
TrialRecord.User.IMGS_PER_BLOCK =IMGS_PER_BLOCK;
TrialRecord.User.NatIMGS_PER_BLOCK =NatIMGS_PER_BLOCK;

end % ======= end of evoStimTCP_userloop =======





