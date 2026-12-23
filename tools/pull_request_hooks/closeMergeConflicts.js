const DAY_MS = 24 * 60 * 60 * 1000;
const BOT_LOGIN = 'github-actions[bot]';
const MARKER_PATTERN =
	/<!--\s*merge-conflict-warning\s+cycleStart=(\d+)\s+closeAt=(\d+)\s*-->/;

export function formatUtcDate(ms) {
	const date = new Date(ms);
	const pad = (value) => String(value).padStart(2, '0');
	return `${pad(date.getUTCDate())}.${pad(date.getUTCMonth() + 1)}.${date.getUTCFullYear()} ${pad(date.getUTCHours())}:${pad(date.getUTCMinutes())} UTC`;
}

export function getCycleStart(events, conflictLabel) {
	let lastLabeledAt = null;
	let lastUnlabeledAt = null;
	let lastReopenedAt = null;

	for (const event of events) {
		const timestamp = Date.parse(event.created_at);
		if (!Number.isFinite(timestamp)) continue;

		if (event.event === 'labeled' && event.label?.name === conflictLabel) {
			if (lastLabeledAt === null || timestamp > lastLabeledAt) {
				lastLabeledAt = timestamp;
			}
		} else if (
			event.event === 'unlabeled' &&
			event.label?.name === conflictLabel
		) {
			if (lastUnlabeledAt === null || timestamp > lastUnlabeledAt) {
				lastUnlabeledAt = timestamp;
			}
		} else if (event.event === 'reopened') {
			if (lastReopenedAt === null || timestamp > lastReopenedAt) {
				lastReopenedAt = timestamp;
			}
		}
	}

	if (
		lastLabeledAt === null ||
		(lastUnlabeledAt !== null && lastUnlabeledAt > lastLabeledAt)
	) {
		return null;
	}

	// Reopening a closed PR while it still keeps the label starts a fresh grace window.
	return lastReopenedAt !== null
		? Math.max(lastLabeledAt, lastReopenedAt)
		: lastLabeledAt;
}

export function findWarningForCycle(comments, cycleStart) {
	let warning = null;
	for (const comment of comments) {
		if (
			comment.user?.type !== 'Bot' ||
			comment.user?.login !== BOT_LOGIN ||
			!comment.body
		) {
			continue;
		}
		const match = comment.body.match(MARKER_PATTERN);
		if (!match) continue;
		const commentCycleStart = Number(match[1]);
		const commentCloseAt = Number(match[2]);
		if (commentCycleStart === cycleStart && Number.isFinite(commentCloseAt)) {
			warning = { closeAt: commentCloseAt };
		}
	}
	return warning;
}

export async function closeMergeConflicts({
	github,
	context,
	core,
	env = process.env,
	now = Date.now(),
}) {
	const conflictLabel = env.CONFLICT_LABEL || 'Merge Conflict';
	const warnAfterDays = Number(env.WARN_AFTER_DAYS ?? 3);
	const closeAfterDays = Number(env.CLOSE_AFTER_DAYS ?? 7);

	if (
		!conflictLabel ||
		!Number.isFinite(warnAfterDays) ||
		!Number.isFinite(closeAfterDays) ||
		warnAfterDays <= 0 ||
		closeAfterDays <= warnAfterDays
	) {
		throw new Error('Invalid merge conflict cleanup configuration');
	}

	const warnAfterMs = warnAfterDays * DAY_MS;
	const closeAfterMs = closeAfterDays * DAY_MS;
	const minGraceAfterWarnMs = closeAfterMs - warnAfterMs;
	const { issues, pulls } = github.rest;

	const isStillConflicted = async (issueNumber) => {
		const { data } = await issues.get({
			...context.repo,
			issue_number: issueNumber,
		});
		return (
			data.state === 'open' &&
			data.labels.some(({ name }) => name === conflictLabel)
		);
	};

	const candidates = await github.paginate(
		issues.listForRepo,
		{
			...context.repo,
			state: 'open',
			labels: conflictLabel,
			per_page: 100,
		},
		({ data }) =>
			data.filter(
				(item) =>
					item.pull_request && item.user?.login && item.user.type !== 'Bot',
			),
	);

	core.info(
		`Found ${candidates.length} open non-bot PR(s) with label "${conflictLabel}".`,
	);

	let failed = false;

	for (const pr of candidates) {
		const issueNumber = pr.number;
		const author = pr.user.login;

		try {
			const events = await github.paginate(issues.listEventsForTimeline, {
				...context.repo,
				issue_number: issueNumber,
				per_page: 100,
			});

			const cycleStart = getCycleStart(events, conflictLabel);
			if (cycleStart === null) {
				core.warning(
					`PR #${issueNumber}: inconsistent timeline for label "${conflictLabel}", skipping.`,
				);
				continue;
			}

			if (now - cycleStart < warnAfterMs) {
				continue;
			}

			const comments = await github.paginate(issues.listComments, {
				...context.repo,
				issue_number: issueNumber,
				per_page: 100,
			});

			const warning = findWarningForCycle(comments, cycleStart);

			if (!warning) {
				if (!(await isStillConflicted(issueNumber))) {
					core.info(
						`PR #${issueNumber}: no longer open or missing "${conflictLabel}", skipping warning.`,
					);
					continue;
				}

				// Always give at least (close - warn) days after posting the warning, even on catch-up runs.
				const closeAt = Math.max(
					cycleStart + closeAfterMs,
					now + minGraceAfterWarnMs,
				);
				const closeDate = formatUtcDate(closeAt);
				const marker = `<!-- merge-conflict-warning cycleStart=${cycleStart} closeAt=${closeAt} -->`;
				const body = [
					marker,
					`@${author}, в этом PR уже более ${warnAfterDays} дней висит метка «${conflictLabel}». Пожалуйста, разрешите конфликты слияния — иначе PR будет автоматически закрыт **${closeDate}**.`,
					'',
					'Если конфликт уже разрешён, убедитесь, что изменения запушены в ветку PR. После снятия метки таймер сбросится.',
				].join('\n');

				await issues.createComment({
					...context.repo,
					issue_number: issueNumber,
					body,
				});
				core.info(
					`PR #${issueNumber}: posted warning for @${author}, scheduled close at ${closeDate}.`,
				);
				continue;
			}

			if (now < warning.closeAt) {
				continue;
			}

			if (!(await isStillConflicted(issueNumber))) {
				core.info(
					`PR #${issueNumber}: no longer open or missing "${conflictLabel}", skipping close.`,
				);
				continue;
			}

			await pulls.update({
				...context.repo,
				pull_number: issueNumber,
				state: 'closed',
			});

			const closeBody = [
				`@${author}, этот PR был автоматически закрыт, так как метка «${conflictLabel}» оставалась на нём более ${closeAfterDays} дней без разрешения конфликтов.`,
				'',
				'Вы можете разрешить конфликты и открыть PR заново.',
			].join('\n');

			await issues.createComment({
				...context.repo,
				issue_number: issueNumber,
				body: closeBody,
			});
			core.info(
				`PR #${issueNumber}: closed due to unresolved "${conflictLabel}".`,
			);
		} catch (error) {
			failed = true;
			core.error(`PR #${issueNumber}: ${error.message || error}`);
		}
	}

	if (failed) {
		core.setFailed('One or more PRs failed to process.');
	}
}
