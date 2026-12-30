#!/usr/bin/env node
/**
 * Lists open GitHub PRs and issues where someone may be waiting on you.
 *
 * Read-only. Needs Node 20+ and an authenticated `gh`. Prints JSON to stdout.
 *
 * Usage: node find-candidates.mjs [--since DAYS] [--repo OWNER/REPO] [--kind pr|issue] [--limit N] [--query "SEARCH"]
 *
 * Direct asks (a mention, a pending review request, a reply in your thread)
 * come first, then everything else, each newest first.
 *
 * --query adds a GitHub search (repeatable), e.g. a label you maintain. Results
 * where nobody has addressed you are listed apart, under `areas`. --repo, --kind
 * and --since apply to these searches too.
 */
import { execFile } from 'node:child_process';
import { parseArgs, promisify } from 'node:util';

const run = promisify( execFile );
const { values: args } = parseArgs( {
	options: {
		since: { type: 'string', default: '90' },
		repo: { type: 'string' },
		kind: { type: 'string' },
		limit: { type: 'string', default: '40' },
		query: { type: 'string', multiple: true, default: [] },
	},
} );

const days = Number( args.since );
if ( ! Number.isFinite( days ) || days <= 0 ) {
	throw new Error( '--since must be a positive number of days' );
}
if ( args.kind && ! [ 'pr', 'issue' ].includes( args.kind ) ) {
	throw new Error( '--kind must be pr or issue' );
}
const limit = Number( args.limit );
if ( ! Number.isInteger( limit ) || limit <= 0 ) {
	throw new Error( '--limit must be a positive integer' );
}
const since = new Date( Date.now() - days * 864e5 ).toISOString().slice( 0, 10 );

const COMMENT = 'url createdAt body author { login __typename }';
const SEARCH = `query($q: String!, $after: String) {
	viewer { login }
	search(query: $q, type: ISSUE, first: 15, after: $after) {
		issueCount
		pageInfo { hasNextPage endCursor }
		nodes {
			__typename
			... on Issue {
				title url number updatedAt createdAt body
				author { login __typename }
				repository { nameWithOwner isPrivate }
				labels(first: 10) { nodes { name } }
				comments(last: 40) { totalCount nodes { ${ COMMENT } } }
			}
			... on PullRequest {
				title url number updatedAt createdAt body isDraft reviewDecision
				author { login __typename }
				repository { nameWithOwner isPrivate }
				labels(first: 10) { nodes { name } }
				comments(last: 40) { totalCount nodes { ${ COMMENT } } }
				reviews(last: 40) { totalCount nodes { state ${ COMMENT } } }
				reviewThreads(last: 40) {
					totalCount
					nodes { id isResolved comments(last: 15) { totalCount nodes { state ${ COMMENT } } } }
				}
				reviewRequests(first: 50) {
					nodes { requestedReviewer { ... on User { login } ... on Team { combinedSlug } } }
				}
				readyForReview: timelineItems(last: 10, itemTypes: [READY_FOR_REVIEW_EVENT]) {
					nodes { ... on ReadyForReviewEvent { createdAt } }
				}
				timelineItems(last: 50, itemTypes: [REVIEW_REQUESTED_EVENT]) {
					nodes {
						... on ReviewRequestedEvent {
							createdAt
							actor { login }
							requestedReviewer { ... on User { login } ... on Team { combinedSlug } }
						}
					}
				}
			}
		}
	}
}`;

const THREAD = `query($id: ID!, $after: String) {
	node(id: $id) {
		... on PullRequestReviewThread {
			comments(first: 100, after: $after) {
				pageInfo { hasNextPage endCursor }
				nodes { state ${ COMMENT } }
			}
		}
	}
}`;

async function graphql( query, variables ) {
	const flags = [ 'api', 'graphql', '-f', `query=${ query }` ];
	for ( const [ name, value ] of Object.entries( variables ) ) {
		if ( value ) {
			flags.push( '-f', `${ name }=${ value }` );
		}
	}
	const { stdout } = await run( 'gh', flags, { maxBuffer: 1 << 28 } );
	return JSON.parse( stdout ).data;
}

// Your reply may be older than the newest 15 comments, so long open threads are read in full.
async function completeThread( thread ) {
	const nodes = [];
	let after;
	do {
		const { comments } = ( await graphql( THREAD, { id: thread.id, after } ) ).node;
		nodes.push( ...comments.nodes );
		after = comments.pageInfo.hasNextPage ? comments.pageInfo.endCursor : null;
	} while ( after );
	thread.comments.nodes = nodes;
}

async function search( q ) {
	const nodes = [];
	let me, after, total;
	do {
		const { viewer, search: page } = await graphql( SEARCH, { q, after } );
		me = viewer.login;
		total = page.issueCount;
		nodes.push( ...page.nodes );
		after = page.pageInfo.hasNextPage ? page.pageInfo.endCursor : null;
	} while ( after );
	if ( nodes.length < total ) {
		console.error( `Partial: got ${ nodes.length } of ${ total } for "${ q }". Narrow --since or --repo.` );
	}
	return { me, nodes };
}

// Quoted lines and code are not addressed to anyone.
const spoken = ( body ) =>
	( body ?? '' )
		.replace( /<!--[\s\S]*?-->/g, '' )
		.replace( /```[\s\S]*?```/g, '' )
		.replace( /^\s*>.*$/gm, '' );
const excerpt = ( body ) => spoken( body ).replace( /\s+/g, ' ' ).trim().slice( 0, 160 );
const isBot = ( author ) => author?.__typename === 'Bot';
// Your own unsubmitted review comes back too; nobody else has seen it.
const submitted = ( c ) => c.state !== 'PENDING';
// A reply inside a thread also creates an empty COMMENTED review, which answers nothing else.
const isReply = ( c ) => c.state !== 'COMMENTED' || !! excerpt( c.body );
const DIRECT = [ 'mention', 'review-request', 'thread-reply' ];
const byDate = ( a, b ) => a.createdAt.localeCompare( b.createdAt );

function assess( item, me, reviewRequested ) {
	const mine = ( c ) => c.author?.login === me;
	const mention = new RegExp( `(^|[^\\w/])@${ me }(?![\\w-])`, 'i' );
	const threads = ( item.reviewThreads?.nodes ?? [] ).map( ( t ) => ( {
		isResolved: t.isResolved,
		comments: t.comments.nodes.filter( submitted ),
	} ) );
	const conversation = [
		...item.comments.nodes,
		...( item.reviews?.nodes ?? [] ).filter( submitted ),
	].sort( byDate );
	const everything = [ ...conversation, ...threads.flatMap( ( t ) => t.comments ) ].sort( byDate );
	const myLast = everything.filter( mine ).at( -1 )?.createdAt ?? null;
	const isMine = item.author?.login === me;
	const asks = [];
	const add = ( kind, c ) =>
		asks.push( { kind, by: c.author?.login ?? 'ghost', at: c.createdAt, url: c.url, text: excerpt( c.body ) } );

	const reviewers = ( item.reviewRequests?.nodes ?? [] ).map( ( r ) => r.requestedReviewer );
	const personal = reviewers.some( ( r ) => r?.login === me );
	// The search also matches requests to your teams. It does not say which team, so list them all.
	const teams = reviewers.flatMap( ( r ) => r?.combinedSlug ?? [] );
	if ( personal || reviewRequested ) {
		const event = ( item.timelineItems?.nodes ?? [] )
			.filter( ( { requestedReviewer: r } ) =>
				personal ? r?.login === me : teams.includes( r?.combinedSlug )
			)
			.at( -1 );
		// CODEOWNERS requests fire when the PR opens or leaves draft, in the author's name.
		const opened = [ item, ...( item.readyForReview?.nodes ?? [] ) ].map( ( e ) => e.createdAt );
		const automatic =
			!! event &&
			opened.some( ( at ) => Math.abs( new Date( event.createdAt ) - new Date( at ) ) < 60e3 );
		asks.push( {
			kind: ! personal
				? 'team-review-request'
				: automatic
				? 'review-request-likely-automatic'
				: 'review-request',
			...( personal ? {} : { teams } ),
			by: event?.actor?.login ?? null,
			at: event?.createdAt ?? null,
			url: item.url,
			answeredSince: !! ( event && myLast && myLast > event.createdAt ),
		} );
	}

	if ( ! isMine && ! myLast && mention.test( spoken( item.body ) ) ) {
		add( 'mention', item );
	}
	// In the main conversation, any later comment or verdict of mine counts as a reply.
	const myLastInConversation = conversation.filter( ( c ) => mine( c ) && isReply( c ) ).at( -1 )?.createdAt ?? '';
	for ( const c of conversation ) {
		if ( mine( c ) || isBot( c.author ) || c.createdAt <= myLastInConversation || ! excerpt( c.body ) ) {
			continue;
		}
		if ( mention.test( spoken( c.body ) ) ) {
			add( 'mention', c );
		} else if ( isMine || myLastInConversation ) {
			add( 'comment-since-my-last', c );
		}
	}
	// Each review thread is answered on its own, or by a later verdict of mine on the whole PR.
	const myVerdict =
		conversation
			.filter( ( c ) => mine( c ) && [ 'APPROVED', 'CHANGES_REQUESTED' ].includes( c.state ) )
			.at( -1 )?.createdAt ?? '';
	for ( const thread of threads.filter( ( t ) => ! t.isResolved ) ) {
		const at = thread.comments.findLastIndex( mine );
		for ( const c of thread.comments.slice( at + 1 ) ) {
			if ( isBot( c.author ) || c.createdAt <= myVerdict ) {
				continue;
			}
			if ( mention.test( spoken( c.body ) ) ) {
				add( 'mention', c );
			} else if ( isMine || at >= 0 ) {
				add( 'thread-reply', c );
			}
		}
	}

	const newestFirst = asks.sort( ( a, b ) => ( b.at ?? '' ).localeCompare( a.at ?? '' ) );
	const direct = newestFirst.filter( ( a ) => DIRECT.includes( a.kind ) && ! a.answeredSince );
	const shown = [ ...direct, ...newestFirst.filter( ( a ) => ! direct.includes( a ) ) ];
	return {
		ref: `${ item.repository.nameWithOwner }#${ item.number }`,
		type: item.__typename === 'PullRequest' ? 'pr' : 'issue',
		title: item.title,
		url: item.url,
		author: item.author?.login ?? 'ghost',
		private: item.repository.isPrivate,
		mine: isMine,
		direct: direct.length > 0,
		draft: item.isDraft ?? false,
		reviewDecision: item.reviewDecision ?? null,
		labels: item.labels.nodes.map( ( l ) => l.name ),
		updatedAt: item.updatedAt,
		myLastActivity: myLast,
		lastHumanActivity: everything.filter( ( c ) => ! isBot( c.author ) ).at( -1 )?.createdAt ?? item.createdAt,
		// The newest 40 of each list, and 15 of a resolved thread, were read, so older activity may be missing.
		truncated:
			[ item.comments, item.reviews, item.reviewThreads ].some( ( l ) => l?.totalCount > 40 ) ||
			( item.reviewThreads?.nodes ?? [] ).some(
				( t ) => t.comments.totalCount > t.comments.nodes.length
			),
		askCount: asks.length,
		asks: shown.slice( 0, 3 ),
	};
}

const scope = `is:open archived:false updated:>=${ since }${ args.repo ? ` repo:${ args.repo }` : '' }`;
const queries = [
	`is:pr review-requested:@me ${ scope }`,
	`is:pr involves:@me ${ scope }`,
	`is:pr reviewed-by:@me ${ scope }`,
	`is:issue involves:@me ${ scope }`,
].filter( ( q ) => ! args.kind || q.startsWith( `is:${ args.kind } ` ) );
const base = await Promise.all( queries.map( search ) );
// GitHub ORs repeated `repo:` qualifiers, so only add the ones a query lacks, then check the results.
const scoped = ( q ) =>
	[
		q,
		'is:open archived:false',
		args.kind && ! /\bis:(pr|issue)\b/.test( q ) && `is:${ args.kind }`,
		args.repo && ! /\brepo:/.test( q ) && `repo:${ args.repo }`,
		! /\bupdated:/.test( q ) && `updated:>=${ since }`,
	]
		.filter( Boolean )
		.join( ' ' );
const inScope = ( n ) =>
	( ! args.kind || n.__typename === ( args.kind === 'pr' ? 'PullRequest' : 'Issue' ) ) &&
	( ! args.repo || n.repository.nameWithOwner.toLowerCase() === args.repo.toLowerCase() ) &&
	n.updatedAt.slice( 0, 10 ) >= since;
const extra = ( await Promise.all( args.query.map( ( q ) => search( scoped( q ) ) ) ) ).map(
	( { me, nodes } ) => ( { me, nodes: nodes.filter( inScope ) } )
);

const found = new Map();
for ( const { me, nodes } of base ) {
	nodes.forEach( ( n ) => found.set( n.url, [ n, me ] ) );
}
for ( const { me, nodes } of extra ) {
	nodes.forEach( ( n ) => found.set( n.url, [ n, me ] ) );
}

// One at a time: these are rare, and bursts trip GitHub's secondary rate limit.
for ( const [ item ] of found.values() ) {
	for ( const thread of item.reviewThreads?.nodes ?? [] ) {
		if ( ! thread.isResolved && thread.comments.totalCount > thread.comments.nodes.length ) {
			// One failed fetch should not cost the rest. The item stays marked as truncated.
			await completeThread( thread ).catch( () =>
				console.error( `Partial: could not read a full review thread on ${ item.url }` )
			);
		}
	}
}

const requestedUrls = new Set(
	base.flatMap( ( { nodes }, i ) =>
		queries[ i ].includes( 'review-requested:' ) ? nodes.map( ( n ) => n.url ) : []
	)
);
const assessed = [ ...found.values() ]
	.map( ( [ item, me ] ) => assess( item, me, requestedUrls.has( item.url ) ) )
	.sort(
		( a, b ) =>
			b.direct - a.direct ||
			( b.asks[ 0 ]?.at ?? b.updatedAt ).localeCompare( a.asks[ 0 ]?.at ?? a.updatedAt )
	);
const candidates = assessed.filter( ( c ) => c.askCount );
const areaUrls = new Set( extra.flatMap( ( { nodes } ) => nodes.map( ( n ) => n.url ) ) );
const areas = assessed.filter( ( c ) => ! c.askCount && areaUrls.has( c.url ) );
// Long discussions whose unread part could hold an ask.
const unverified = assessed
	.filter( ( c ) => ! c.askCount && c.truncated && ! areaUrls.has( c.url ) )
	.map( ( { ref, title, url, myLastActivity, lastHumanActivity } ) => ( {
		ref,
		title,
		url,
		myLastActivity,
		lastHumanActivity,
	} ) );
console.log(
	JSON.stringify(
		{
			since,
			scanned: found.size,
			matched: candidates.length,
			candidates: candidates.slice( 0, limit ),
			areas: areas.slice( 0, limit ),
			unverified: unverified.slice( 0, limit ),
		},
		null,
		1
	)
);
