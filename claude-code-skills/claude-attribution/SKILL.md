---
name: claude-attribution
description: "Use when anything Claude drafted is about to be posted under Adam's name - a GitHub comment, issue, PR description, code review reply, Trac ticket or comment - or when a PR or issue needs its 'AI Use' section. Also use when revising such a draft, when a reader could not tell Claude's words from Adam's, or when a draft carries a byline that does not name the model."
---

# Claude attribution

Adam discloses when Claude wrote something for him. A reader should be able to answer three questions at a glance, without reading carefully:

1. **Which words are Claude's?** The drafted text sits behind a block quote bar, folded into a `<details>` block whose `<summary>` says it is Claude's.
2. **Which Claude?** The byline names the model and version: "Claude (Opus 5.5)".
3. **What did Claude do?** Wrote, investigated, reviewed, drafted - said in a fresh line each time, not a rubber stamp.

Why the boundary matters, in a reviewer's own words ([Gutenberg#81397](https://github.com/WordPress/gutenberg/pull/81397#issuecomment-5429568461)): "I can't tell from your comment if your reply is the Claude generated response or your own take on this topic... I want to feel like we're collaborating together, and it will help me a lot if I can know when I'm chatting with you, or chatting with an LLM."

Pairs with [adams-voice](../adams-voice/SKILL.md), which governs how the writing sounds, and [post-review-gate](../post-review-gate/SKILL.md), which governs the handoff before posting - including which posts skip Adam's review, such as replies to bots. This skill governs the byline, the boundary, and whose words go where.

## Quick reference

| Posting | Byline | `<details>` wrapper | Block quote | AI Use footer | "Generated with" line |
|---|---|---|---|---|---|
| GitHub comment, review reply | Yes, as the `<summary>` | Yes | Yes | No | When the project policy or harness calls for it |
| GitHub issue | Yes, as the `<summary>` | Yes | Yes | Yes | Yes |
| PR description | Yes, as the `<summary>` | Yes | Yes | Yes, with "I will review and test." when the PR has code | Yes |
| Trac comment | Yes, as an italic `''...''` line | No - Trac has no `<details>` | Yes | No | When the project policy or harness calls for it |
| Trac ticket | Yes, as an italic `''...''` line | No - Trac has no `<details>` | Yes | Yes | Yes |
| One-line reply Adam would write himself ("Fixed in a1b2c3d.") | No | No | No | No | No |

Every byline and every footer names the model. One byline per post: no second hand-written "written with Claude" line at the bottom of a comment. The "Generated with" line is separate, see below.

## Shape of an attributed post

The parts, in order:

1. **The intro, at the left margin - optional.** A sentence or two in Adam's voice: who it is for, the upshot, and the question if there is a real one. See "The intro" below. Skip it when there is nothing for it to say, and start at `<details>`.
2. **A `<details>` block, collapsed, with the byline as its `<summary>`.** The summary is one plain line naming Claude and the model. There is no separate byline line above it.
3. **The Claude-drafted body, block quoted, inside the details.** Every line prefixed with `> `, including blank lines between paragraphs, so the quote bar runs the full height of the response.
4. **No prose after the details.** The post ends where the body ends - on the last finding, or on a plain statement of what is still open. No closing line, no question, no sign-off. The only things that can follow, outside the details, are the fixed trailers: the `## AI Use` section on a PR or issue, and the "Generated with" line wherever the Quick reference calls for one.

Collapsing Claude's part keeps the post short to the eye and leaves the top of it - the intro - as the part Adam edits and the reader sees first.

Raw markdown:

```markdown
<details>
<summary>Claude (Opus 5.5) chased this down, here is where it landed</summary>

> The regression traces back to the `current_user_can` check in
> `edit-post/src/hooks.js`. Removing that check restores the preview, though
> why it returns true and still breaks isn't clear yet.
>
> Not yet confirmed on a clean install.

</details>
```

See "Details mechanics" below for the blank lines GitHub needs, and for Trac, which has no `<details>`.

## Name the model

The byline says which model wrote the text, in parentheses after the name: `Claude (Opus 5.5)`, `Claude Code (Opus 5.5)`.

- **Read the model from your own session, every time.** The environment section of your system prompt states the model you are running as ("You are powered by the model named ..."). Use that. The examples in this skill say "Opus 5.5" because that is what wrote them - do not copy it, and do not carry over the model named in an earlier draft, an older comment in the thread, or a commit trailer.
- **Family and version, nothing else.** "Opus 5.5", not "claude-opus-5-5", not "Claude Opus 5.5 (1M context)". If all you have is a model ID, convert it: `claude-opus-5-5` becomes "Opus 5.5".
- **If the session does not state the model, write plain "Claude".** A missing version is fine. A guessed one is a false statement under Adam's name.
- **Subagents:** if a subagent on a different model drafted the text, name the model that wrote it when you know it. When you do not, write plain "Claude" - your own model did not write those words.
- **Once per byline.** The summary names the model. So does the AI Use footer, because a reader may see only one of them. The body does not mention it.

## The intro

Anything outside the quote bar reads as Adam speaking in person. The intro is the only prose out there, it sits above the `<details>` block, and it is the part Adam reads and adjusts most carefully before a post goes out.

- **It goes first because it is the part that gets read.** Claude's part is collapsed, and many readers never open it. Whatever they must not miss - who this is for, the upshot, anything they are being asked - goes above the `<details>` block.
- **One or two sentences, in Adam's voice** per [adams-voice](../adams-voice/SKILL.md). "Both of these should be fixed in #87293 now @annezazu - it isn't in the Playground bundle yet." The findings and the detail stay in the quote.
- **Use what Adam said when he said it.** His take, his decision, his thanks, his question, from the conversation or from his edits to the draft file. Tidy a rough dictation into a sentence; do not add to it.
- **Do not invent his opinion or a commitment he has not made.** "I lean toward the `<select>` here" and "I'll get a patch up today" are his to say. Drafts post after five minutes whether or not he has read them, so a made-up line goes out as a statement he never made. What the intro can always say without him: who it is addressed to, what was done, where it stands.
- **@mentions go here**, never inside the quote. A mention notifies the person, which is a request for their attention even when the sentence is a statement. Inside the quote write "the reporter" or "the reviewer".
- **No intro is fine.** It is not a slot to fill. When the summary and the quote say everything, the post starts at `<details>`.
- **Claude also writes three unquoted lines of its own**: the `<summary>` byline, the AI Use footer, and the "Generated with" line. Keep them to facts about what Claude did. "I will review and test." in the footer is a standing commitment Adam has made for every PR with Claude-written code, so it needs no fresh say-so from him.

## No prose after the details, and no question for the sake of one

Posts used to end with a question below the quote, every time. It read as a template being filled in - often there was no real question behind it - and a reader who skips the collapsed block never reaches it anyway.

- **The quote, closed by `</details>`, is the last prose in a comment.** No question, no "let me know", no "Thoughts?", no thanks, no summary line after it. A "Generated with" line, when the project policy or harness calls for one, is the tool's stamp rather than prose and still goes at the very end.
- **Inside the quote, state what is unknown instead of asking.** End on the last finding or the open item, flat: "Not yet confirmed on a clean install." "Whether this should default to on is undecided."
- **A real question goes in the intro.** Real means all three: the answer changes what happens next, the reader is the one who can give it, and it is not already answered in the thread or the code. "Does one card showing both match what you expected, or would you rather accept the bold separately?" passes when the design really is open and waiting on that person.
- **Most posts have no question.** "Does that match what you're seeing?", "What do you think?", "Does this look right to you?" are reflexes, not questions. If dropping it loses nothing, drop it.
- **One question, asked once.** Not in the intro and again as an open item in the quote. Several real questions means the post is a discussion starter: say so in the intro and list them in the quote as open items.
- **Tell Adam about the question in chat** when the post goes through the review gate, alongside the review-gate alert: quote the intro and say what the question is waiting on, so he can reword it or cut it.

## Non-negotiables

Vary everything except these:

- **Wrap the drafted body in `<details>` with a `<summary>` byline, and block quote it.** Every line of the body, including the blank lines between paragraphs. A quote that stops after the first paragraph is worse than none, because the rest reads as Adam's. Leave the details collapsed - no `open` attribute.
- **Name Claude and the model.** `Claude (Opus 5.5)` or `Claude Code (Opus 5.5)`, with your own model. No coy "with a little help from a friend".
- **Say what Claude did.** Wrote, investigated, drafted, reviewed, dug into. A reader should know whether Claude produced the words, the code, or both.
- **Keep the summary to one line.** Roughly 14 words or fewer. It is a label, not an introduction. Plain text, no underscores or bold - the disclosure triangle already marks it as a label - and no trailing colon, since nothing follows it on the same line.
- **Keep "I will review and test." in the AI Use footer of any PR that contains code.** That is a promise Adam is making, not a flourish. Never joke it away, never drop it.
- **No "I" or "my" inside the quote.** Recast per the Attribution rules in adams-voice. Commitments to next steps are Adam's: write "the PR still needs the CSS fix", not "I will update the PR".
- **Do not claim Adam's review or agreement.** "I consulted with Claude and arrived at this" says he weighed it and signed off. Unless he did, the byline says only what Claude did.

## Building a fresh byline

Three slots:

1. **Who did the work** - Claude (model), Claude Code (model), "I asked Claude (model)"
2. **What it did** - dug in, chased it down, read the whole thread, reviewed the diff, wrote the fix, tested against the beta
3. **The handoff** - "here is what it found:", "write-up below:", "which reports:", "here is where it landed:"

Not every line needs all three. "Review notes from Claude (Opus 5.5):" works on two.

Tune the verb to the actual work. "Dug into" and "chased this down" suit an investigation; "review notes" suits a review; "wrote the code and this description" suits a PR. Naming the specific thing - "tested the plugin against 7.2 beta 5" - beats any stock phrase, and is what keeps a week of bylines from sounding alike.

"I asked Claude" is fine when Adam did ask, which is the usual case. Use the Claude-as-subject form when Claude acted on its own initiative inside a larger task (filing an issue it noticed while doing something else).

## Phrase bank - summaries

A palette, not a fixed list. Prefer a line that fits the specific thread. Swap in your own model. Drop the trailing colon inside `<summary>`; keep it on Trac, where the line sits above the quote.

- Written by Claude (Opus 5.5):
- Claude (Opus 5.5) chased this down, here is where it landed:
- I asked Claude (Opus 5.5) to dig into this, here is what it found:
- Review notes from Claude (Opus 5.5):
- Claude Code (Opus 5.5) wrote the code and this description:
- I pointed Claude (Opus 5.5) at the failing test and it came back with:
- Claude (Opus 5.5) read through the whole thread, here is its take:
- Write-up from Claude Code (Opus 5.5), which also made the fix:
- While testing screen reader output, Claude (Opus 5.5) noticed this:
- Claude (Opus 5.5) did the digging here, findings below:
- I asked Claude (Opus 5.5) to sanity check this, and it says:
- Update from Claude (Opus 5.5) after the rebase:

## Phrase bank - AI Use footers

For PRs and issues. Not quoted, not italic - the `## AI Use` heading already sets it apart. Say which parts Claude produced (code, tests, description), name the model, and keep the review commitment when code is involved.

- Claude Code (Opus 5.5) wrote the fix, the test and this description. I will review and test.
- I told Claude (Opus 5.5) what I wanted and it wrote this code. I will review and test.
- Claude Code (Opus 5.5) did the typing here, I did the asking. I will review and test.
- Built with 🤖 Claude Code (Opus 5.5) over a few rounds of back and forth. I will review and test.
- Claude (Opus 5.5) found the cause, wrote the fix, and drafted this description. I will review and test.
- Description written with 🤖 Claude Code (Opus 5.5). (Description only, no code - no review commitment needed.)
- Claude (Opus 5.5) wrote up this issue from a QA pass. (Issue, no code.)

## Register: plain, with a light touch

Aim for the modest, plain-spoken humor already in Adam's vocabulary - "wonky", "took another swing at it". A light turn of phrase, then get out of the way.

Good: "Claude (Opus 5.5) took a deep dive on this one and came up with this:"

Too much: "🚀 Behold! My silicon apprentice has spoken! 🤖✨"

- One idea per line. No stacked jokes, none at the reader's expense.
- Do not invent effort or facts. "Claude spent three hours on this" is a lie if it did not.
- Emoji: 🤖 is fine in the AI Use footer where it is already conventional. Summaries stay emoji-free.
- Do not repeat a byline already used in the same thread. Before writing one, read the earlier bylines in the thread, and the draft files that the last few `~/.claude/posts-log.md` entries for the same repo point to, and pick a different shape.

**When the thread is heavy** - a security issue, real breakage or data loss, a heated thread, a release blocker, a first reply to a frustrated reporter - use the plainest line there is: "Written by Claude (Opus 5.5):" or "I asked Claude (Opus 5.5) to look into this, here is what it found:". Playfulness reads as not taking the problem seriously. The details, the block quote and the model name stay either way.

## Details mechanics

GitHub renders markdown inside `<details>` only with blank lines around it:

```markdown
<details>
<summary>Review notes from Claude (Opus 5.5)</summary>

> First line of the body.
>
> Last line of the body.

</details>
```

- **A blank line after `</summary>`** and **a blank line before `</details>`.** Without them the quote shows as literal `>` characters.
- **`<details>` and `<summary>` start at the left margin**, never behind `> `.
- **No markdown inside `<summary>`.** Plain words only; backticks and underscores render inconsistently there. Name a function in the body instead.
- **One `<details>` per post.** The whole Claude-drafted body goes in it.
- **Trac has no `<details>`.** Fall back to an italic byline line above the quote, in Wiki formatting: `''Claude (Opus 5.5) went back over the geometry here:''`, then the `>` quoted body.

## Block quote mechanics

- **Code blocks inside the quote** need `> ` on the fence lines too:

  ````markdown
  > Try this:
  >
  > ```js
  > await editor.canvas.locator( 'role=button' ).click();
  > ```
  ````
- **Do not quote a third party inside the quote.** Nested `> >` is unreadable and muddles who said what. Name the person and paraphrase instead.
- **Lists, tables, and images** all work behind `> ` - prefix every line.
- **Trac** uses the same `>` citation prefix, so the quote carries over unchanged - only the `<details>` wrapper is dropped.

## "Generated with" lines

A "Generated with Claude Code" line, with a session link when the harness supplies one, is the tool's stamp:

- **PRs, issues, Trac tickets: include it.**
- **Full-length comments and review replies: include it when the project's AI policy asks for one or the harness supplies one** for that kind of post.
- **Where a project's AI policy gives its own wording, use that wording.** Check the repo's contributing docs or AI policy before a first post there.

It goes at the very end, unquoted - after the AI Use section on a PR or issue. It sits alongside the byline and never replaces it: the byline marks which words are Claude's and names the model, the generated-with line is the tool's stamp.

Leave it off a one-line reply Adam would write himself, such as "Fixed in a1b2c3d." Those carry no byline, no details, no quote, and no trailer, and they skip the review gate. A one-line reply that carries Claude's own claim or opinion is not one of these - it passes through the authorship test below and gets the byline, details and quote (see [post-review-gate](../post-review-gate/SKILL.md)).

## Short replies still skip the byline

A reply of one sentence that Adam would write himself needs no attribution: "Updated in a1b2c3d.", "Good catch, fixed in 9f8e7d6.", "perfect, thanks". Adding a collapsed block and a quote bar to a six-word reply is worse than adding nothing.

The test is who wrote the words, not how long they are. If Claude drafted sentences that carry a claim or an opinion and Adam is passing them along as-is, attribute and quote them even when they are short. If Adam rewrote the draft in his own words, it is his - post it plain.

## Replies to bots

A reply to a bot (Copilot, CodeRabbit) posts directly, without Adam's review; [post-review-gate](../post-review-gate/SKILL.md) defines what counts as one. The attribution is unchanged, because people read those threads later: same byline, `<details>` and quote, and the same exception for a one-line "Fixed in a1b2c3d." Start at `<details>` with no intro unless Adam supplied the words, since nobody checks the intro before it goes out in his voice.

## Examples

Raw markdown, so the quoting is visible. Written by Opus 5.5 - a different model writes its own name.

A second opinion, where Adam gave his lean and a question in the conversation ("tell them I lean select for keyboard reasons, and ask Riad which way he leans"). The question sits in the intro, nothing follows the details:

```markdown
I lean toward the `<select>` here, mostly for the keyboard behavior. Which way do you lean @youknowriad?

<details>
<summary>I asked Claude (Opus 5.5) to sanity check this, and it says</summary>

> Both approaches work, but the `<select>` fallback keeps keyboard behavior
> consistent with core and avoids the focus trap noted in #26476. The
> autocomplete is nicer above ~50 authors.

</details>
```

A reply to a tester, where Adam only said "let Anne know these are fixed". The intro says who it is for and where things stand, and carries the one question that is really waiting on her:

```markdown
Both of these should be fixed in #87293 now @annezazu - it isn't in the Playground bundle yet. Would you rather see the bold as its own suggestion to accept separately?

<details>
<summary>Claude (Opus 5.5) worked through both reports, here is what changed</summary>

> **Edit on a suggestion card.** Reproduced: text written into the
> suggestion's own note stayed behind as an ordinary note after Reject. Edit
> is now removed from a suggestion's card, the same way Delete was.
>
> **Bolding text you just suggested.** The bold is folded into the addition
> rather than opening a second suggestion, and the card now says so with an
> "Add formatting: bold" line.

</details>
```

The first comment again when Adam said nothing beyond "post the analysis" and nothing is waiting on the reader - no intro, no question:

```markdown
<details>
<summary>Claude (Opus 5.5) compared the two approaches</summary>

> Both approaches work, but the `<select>` fallback keeps keyboard behavior
> consistent with core and avoids the focus trap noted in #26476. The
> autocomplete is nicer above ~50 authors.
>
> Where the cutoff between the two should sit is still undecided.

</details>
```

A security report - plain summary, no play:

```markdown
<details>
<summary>Written by Claude (Opus 5.5)</summary>

> The nonce check runs after the option is written, so the write happens
> regardless of the check result. Reordering the two fixes it.
>
> No patch is up yet.

</details>
```

A PR description:

```markdown
<details>
<summary>Claude Code (Opus 5.5) wrote the fix and this description</summary>

> Fixes https://github.com/WordPress/gutenberg/issues/12345
>
> The teardown ran before the async upload resolved, so the fixture was gone
> by the time the assertion fired. Awaiting the upload promise fixes it.

</details>

## AI Use

Claude Code (Opus 5.5) did the typing here, I did the asking. I will review and test.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
```

A Trac comment - no `<details>` there, so the byline goes back to an italic line in Wiki formatting:

```
''Claude (Opus 5.5) traced the failing test:''

> The fixture is torn down before the async upload resolves. Awaiting the
> upload promise fixes it locally; not yet run on CI.
```

## Anti-patterns

- A byline that says only "Claude", when the session states the model.
- A model name copied from this skill's examples or from an earlier comment instead of read from the session. A guessed version.
- Prose after the quote in a comment: a closing question, an @mention asking for input, "let me know", a thanks, a wrap-up line. (The `## AI Use` section and a called-for "Generated with" line are trailers, not prose.)
- A question asked because the post seemed to want one. A question buried inside or below the quote instead of in the intro.
- An intro on every post, or an intro that restates the quote.
- Writing Adam's opinion, reaction, or commitment in the intro when he did not say it.
- Leaving the drafted body unquoted, or quoting only the first paragraph and letting the rest run at the left margin.
- Burying Adam's own words inside the quote.
- Nesting a third party's quote inside the Claude quote - `> >` reads as noise.
- A second hand-written byline at the bottom of a comment ("Comment written with Claude Code.") on top of the summary.
- Dropping the "Generated with" line from a PR, issue, or full comment when the project policy or harness calls for it. Adding one to a "Fixed in a1b2c3d." reply.
- The identical byline on every comment across a thread or a week of threads.
- A playful summary on a security issue, a data-loss report, or a contentious thread.
- Dropping "I will review and test." from a PR that contains Claude-written code.
- Emoji pileups, exclamation stacks, or hype words (revolutionary, blazing, magic) in the line.
- Claiming effort, duration, certainty, or Adam's sign-off that did not happen.
- Multi-line or multi-sentence summaries. Markdown inside `<summary>`.
- An italic byline line above the details on GitHub - the summary is the byline now. A details block left `open`, or missing the blank lines that let the quote render.
- A byline on a one-line reply Adam would have written himself.
