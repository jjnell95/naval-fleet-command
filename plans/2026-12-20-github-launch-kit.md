# GitHub launch kit

What the 20 December 2026 README rewrite could not do from a branch. Three parts: settings to paste in (five minutes), decisions that are the owner's to make, and draft posts for the places the audience already reads.

## Where the repository stood

One star, one fork, no website link in the About box, four topics, no licence, no release. The README was a 63 KB manual: accurate, and unreadable as a first impression. The landing page at jjnell95.github.io/naval-fleet-command was already doing the selling; the repository was not sending anyone to it.

The README's job is conversion. It does not create traffic. Traffic comes from the three places in the last section.

## 1. Settings to paste in

Repository settings cannot be written from a pull request.

**About box** (gear icon, top right of the repository page)

Description:

```
Free naval command sim that runs in your browser. Build the picture from uncertain contacts, fight a carrier group in 2027 or escort a convoy in 1990, and build fleets of up to 1,000 hulls. Made with Godot 4.
```

Website:

```
https://jjnell95.github.io/naval-fleet-command/
```

Topics (GitHub allows twenty; the first four are the existing ones):

```
military-simulation naval naval-battle-game naval-combat godot godot-engine godot4 gdscript game browser-game html5-game webgl naval-warfare wargame simulation-game strategy-game real-time-strategy cold-war submarine single-player
```

In the same dialog, untick **Packages** and **Deployments**. They are empty and take sidebar space from the play link.

**Social preview** (Settings → General → Social preview): upload `docs/social-preview.jpg`. It is 1280 × 640, the size GitHub asks for. This is the image every Reddit, Discord, Slack and X link to the repository will show. Without it the card is the owner's avatar and a block of text.

**Profile:** pin the repository.

The issue labels `catalogue` and `mission` used by the new issue forms already exist.

## 2. Decisions

| Decision | Why it matters | Recommendation |
|---|---|---|
| Licence | With no licence nobody may legally fork, modify or redistribute, and the README cannot say "open source". Players do not care. Contributors, modders and anyone packaging the game do. | MIT for the code, CC BY-NC-SA 4.0 for art, audio and missions. That keeps a commercial release of the art in the owner's hands while letting people read, fix and extend the code. Nothing in the provenance blocks it: Natural Earth and GMTED2010 are public domain, the fonts are OFL, the voices come from Apache-2.0 weights. |
| Native downloads | Done on 20 December: Windows, macOS and Linux presets and a release workflow. Nothing is downloadable until the first release is published. | After merging, run **Desktop builds** from the Actions tab with `v1.0.0`. It leaves a draft release. Start the Windows and macOS archives on real machines, then publish. Only the Linux build has been run. |
| Code signing | Unsigned builds warn on first launch, and the macOS warning takes a trip to System Settings to clear. Some players will stop there. | Not yet. An Apple Developer membership has long been $99 a year (not rechecked today), and a Windows certificate is a separate purchase. Revisit when download numbers justify it; until then the browser link is the front door. |
| Naming the comparables | The audience searches for Harpoon, Jane's Fleet Command, Dangerous Waters, Cold Waters, Command: Modern Operations and Sea Power. The README says "late-1990s fleet-command games" and names none of them. | One sentence, "for players of", is ordinary nominative use and is how this audience finds things. It was left out of the rewrite because the project's own notes deliberately avoid the 1999 title's name. Reverse that on purpose or not at all. |
| Discussions | Mission sharing is the one loop that brings players back to the repository. | Leave it off until there are a few dozen players. An empty forum reads worse than none. The **Share a mission** issue form covers it for now. |

## 3. Where the players are

Ranked by expected return for an hour of work.

1. **itch.io.** Upload the web archive from the release (or zip `docs/play/` yourself) as an HTML5 game, 1600 × 900, fullscreen button on, tagged naval, simulation, strategy, wargame, godot. itch is where free browser games get found, and it gives the game a download count and a comments thread. Check the page first on a second machine: the split packs load by relative path and should work, but that is untested here.
2. **The clip.** Done: `docs/2026-12-20-picket-line-raid.gif` (960 px, 5 MB) leads the README and `docs/2026-12-20-picket-line-raid.mp4` (1600 × 1000, 1.5 MB) is the landing page hero. It is 23 seconds of The Picket Line at double speed with nobody giving orders, so two missiles reach the carrier. Attach the MP4 to every post below. It is silent and unattended; a second clip of you fighting the raid at 1× with crew voice on would sell the game better, and that one has to be recorded on a real machine with sound.
3. **r/godot** (Showcase flair), **r/computerwargames**, **Show HN**. One each, a day apart, so comments can be answered. Then the naval sim forums: Grogheads, the SubSim Radio Room, the Matrix Games general forum.

The posts should lead with the browser link, not the repository. Stars follow players.

## Draft posts

Every figure below is in the repository. Add a line about why the game exists; it is the part readers respond to and nobody else can write it.

**Show HN**

Title:

```
Show HN: A naval command sim that runs in the browser, built with Godot 4
```

Body:

```
Play: https://jjnell95.github.io/naval-fleet-command/
Source: https://github.com/jjnell95/naval-fleet-command

You command a task force from a chart. You never see the truth, only what your radars, sonars, ESM and lookouts report. A passive sonar contact is a bearing with no range until you manoeuvre or cross it with another one, and tracks go stale. The computer opponent works from its own held tracks too, so it has to find you before it can shoot.

Seventeen missions across 1990 and 2027, a battle planner, and a fleet builder that goes to 1,000 hulls (at that size the clock runs slow in a browser). 205 platforms, 148 weapons, 175 sensors. Public identities and fits are sourced in the repository; performance values are game estimates and labelled as such.

It is GDScript on Godot 4.7.2, exported to WebAssembly. Desktop only: it needs a keyboard. First load is roughly 150 MB, cached after that.

[TK: one or two sentences on why you built it]

I would like to hear where the sensor model is wrong.
```

**r/godot**

Title:

```
I built a fleet-command sim in Godot 4.7 that runs in the browser: 205 platforms, a 1,000-hull fleet builder, and an AI that only knows what its sensors tell it
```

Body: the clip, the play link, then two paragraphs on what was hard in Godot specifically. Candidates from the changelog: splitting the Web export into separate packs, keeping frame pacing even at 60× time compression, and holding sensor cycles down in thousand-unit fleets. That subreddit rewards the engineering story over the pitch.

**r/computerwargames**

Title:

```
Free browser naval sim in the old fleet-command mould: 1990 Norwegian Sea and 2027 Taiwan Strait, with fog of war for both sides
```

Body: the clip, the play link, the "What is modelled" list from the README, and the "Simplified or absent" line straight after it. This audience will find the gaps in an hour. Naming them first earns more than hiding them.
