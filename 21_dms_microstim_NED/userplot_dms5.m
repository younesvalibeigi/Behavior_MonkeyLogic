function cond_no = userplot_dms5(TrialRecord, MLConfig) %#ok<INUSD,STOUT>
% USERPLOT_DMS5  Psychometric curves for dms5, one curve per kind of trial.
%
%   P(report MEI) for LEI/MEI stimuli, P(report radial) for cir/rad stimuli.
%     LEI_k / cir_k : 1 - correct / (correct + wrong)
%     MEI_k / rad_k : correct / (correct + wrong)
%     mid           : LEI_mid and MEI_mid (cir_mid and rad_mid) pooled (same image)
%   Error bars: binomial SE sqrt(p(1-p)/n). Only trials ending in 0 (correct) or 5 (wrong).
%
%   Curves (kept separate, never mixed):
%     training   conditions 1..4*num_morph (any training algorithm:
%                bias_correction modes, contrast, morph levels)           grey
%     control    microstimulation experiment, no stimulation (101..)      black
%     monopolar  microstimulation experiment, monopolar (201..)           #7fbf7b
%     bipolar    microstimulation experiment, bipolar (301..)             #af8dc3
%
%   Levels, labels and x positions come from TrialRecord.User.dms5_info
%   (set by dms5_userloop from the stimulus folder).

    ax = gca;
    cla(ax);
    if ~isfield(TrialRecord.User, 'dms5_info') || isempty(TrialRecord.User.dms5_info)
        title(ax, 'dms5: waiting for the first trial');
        return
    end
    info      = TrialRecord.User.dms5_info;
    num_morph = info.num_morph;
    n_points  = 2*num_morph - 1;
    x         = info.x;

    conditions = TrialRecord.ConditionsPlayed;
    errors     = TrialRecord.TrialErrors;
    n = min(numel(conditions), numel(errors));
    conditions = conditions(1:n);  errors = errors(1:n);

    groups = struct( ...
        'name',   {'training', 'control', 'monopolar', 'bipolar'}, ...
        'offset', {0, 100, 200, 300}, ...
        'color',  {[0.60 0.60 0.60], [0 0 0], [127 191 123]/255, [175 141 195]/255});

    hold(ax, 'on');
    hL = gobjects(0);  lab = {};
    for g = 1:numel(groups)
        c = conditions - groups(g).offset;                 % morph-level condition 1..4*num_morph
        valid = c >= 1 & c <= 4*num_morph & ismember(errors, [0 5]);
        if ~any(valid), continue; end
        [p, nv] = psychometric(c(valid), errors(valid), num_morph, n_points);
        se  = sqrt(p .* (1 - p) ./ nv);
        col = groups(g).color;
        hL(end+1) = errorbar(ax, x, p, se, 'o-', 'LineWidth', 1.5, 'Color', col, ...
            'MarkerFaceColor', col, 'CapSize', 4); %#ok<AGROW>
        lvl0 = valid & c <= 4;                              % level 0 (LEI_0/MEI_0 or cir_0/rad_0)
        perf0 = sum(lvl0 & errors == 0) / max(sum(lvl0), 1);
        lab{end+1} = sprintf('%s: %.0f%% at level 0, N = %d', groups(g).name, 100*perf0, sum(valid)); %#ok<AGROW>
    end
    plot(ax, [min(x) max(x)], [0.5 0.5], 'k--', 'HandleVisibility', 'off');
    hold(ax, 'off');

    ylim(ax, [0 1]);
    xlim(ax, [min(x) - 0.05, max(x) + 0.05]);
    xticks(ax, x);
    xticklabels(ax, info.labels);
    xtickangle(ax, 45);
    set(ax, 'TickLabelInterpreter', 'none');
    xlabel(ax, info.xLabel);
    ylabel(ax, info.yLabel);
    grid(ax, 'on');
    if ~isempty(hL)
        legend(ax, hL, lab, 'Location', 'northwest', 'FontSize', 8, 'Interpreter', 'none');
    end

    ttl = sprintf('Valid trials: %d', sum(ismember(errors, [0 5])));
    if isfield(TrialRecord.User, 'ms_status') && ~isempty(TrialRecord.User.ms_status)
        ttl = sprintf('%s  |  microstim %s', ttl, TrialRecord.User.ms_status);
    end
    title(ax, ttl, 'FontSize', 10, 'Interpreter', 'none');
end

function [p, nv] = psychometric(c, e, num_morph, n_points)
% P(report B) per level. Conditions 4k+1, 4k+2 = sample A_k; 4k+3, 4k+4 = sample B_k.
    p  = nan(1, n_points);
    nv = zeros(1, n_points);
    for k = 0:num_morph-1
        isA = ismember(c, 4*k + [1 2]);
        isB = ismember(c, 4*k + [3 4]);
        a_correct = sum(isA & e == 0);  a_wrong = sum(isA & e == 5);
        b_correct = sum(isB & e == 0);  b_wrong = sum(isB & e == 5);
        if k < num_morph - 1
            iA = k + 1;
            iB = n_points - k;
            nv(iA) = a_correct + a_wrong;
            if nv(iA) > 0, p(iA) = a_wrong / nv(iA); end      % chose B although sample was A
            nv(iB) = b_correct + b_wrong;
            if nv(iB) > 0, p(iB) = b_correct / nv(iB); end
        else                                                  % mid: both halves pooled
            iMid = num_morph;
            nv(iMid) = a_correct + a_wrong + b_correct + b_wrong;
            if nv(iMid) > 0, p(iMid) = (b_correct + a_wrong) / nv(iMid); end
        end
    end
end
