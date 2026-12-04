---
title: "Why So Many State Management Libraries Exist"
description: "A plain-English deep dive into why declarative frameworks like React and Flutter led to dozens of state management libraries — what goes wrong, and the real root cause behind all of them."
outline: [2, 3]
---

# Why So Many State Management Libraries Exist

Almost everyone who learns React, Flutter, SwiftUI, or Jetpack Compose asks the exact same question sooner or later:

> *"If these modern UI frameworks are supposed to make building apps easier, why do we need Redux, MobX, Zustand, Jotai, Signals, Provider, BLoC, Riverpod, TanStack Query, and twenty other libraries just to keep track of some data?"*

It is easy to think developers just love inventing new tools. In reality, **all of those libraries exist because of one big trade-off** hidden inside how modern UI frameworks work.

Once you see that root cause clearly, every weird rule, bug, and state management library suddenly clicks into place.

---

## 1. The Big Trade-Off: Old UI vs. Modern Declarative UI

To see what goes wrong, compare how screens were built *before* React and Flutter to how they work today.

### The Old Way (Imperative UI): Every Piece of the Screen Held Its Own Data

In older frameworks (Android `View`, iOS `UIKit`, jQuery, desktop toolkits), every button, text box, and label was a **permanent object living in memory**.

- When a screen opened, your app created a `titleLabel` and a `submitButton`, and those exact objects stayed alive the whole time.
- When something changed, you updated them **by hand**:
  ```text
  spinner.visible = false
  titleLabel.text = "Saved!"
  submitButton.enabled = true
  ```
- **Notice something crucial:** Because the label object stayed alive on screen, **the UI and the memory lived in the same place**.

The problem with this old way was **forgetting an update**. If a screen had 5 different things that could happen (loading, error, empty, offline, logged out), you had to manually update every widget in every branch of your `if/else` code. Miss one line—like forgetting `spinner.visible = false` when an error happens—and the spinner stayed spinning on top of the error message forever.

### The Modern Way (Declarative UI): Draw the Whole Screen Fresh From Data

React, Flutter, SwiftUI, and Jetpack Compose fixed that problem with a brilliant rule:

> **Stop updating widgets one by one. Instead, write a function that takes your current data (`state`) and returns what the screen should look like right now.**

```text
Screen = render(state)
```

Whenever any data changes, the framework runs your function again from top to bottom, compares the new description to what is currently on screen, and updates only what looks different.

```mermaid
flowchart LR
    subgraph OLD ["Old Way: Updating Widgets by Hand"]
        direction TB
        E1["API finishes / User clicks"] --> C1["Your handler runs"]
        C1 -->|"Remember to hide"| V1["Spinner Widget<br/>(lives permanently in RAM)"]
        C1 -->|"Remember to change"| V2["Title Text<br/>(lives permanently in RAM)"]
        C1 -.->|"Oops, forgot this case!"| V3["Save Button stays disabled!<br/>(Screen out of sync bug)"]
    end

    subgraph NEW ["Modern Way: Screen = render(state)"]
        direction TB
        S["Current Data (state)"] -->|"Re-run function"| F["Build fresh UI description<br/>(Throws away old description)"]
        F --> D["Framework compares<br/>old vs. new screen"]
        D -->|"Applies minimal changes"| N["Screen matches data 100%<br/>(Never forgets a branch)"]
    end
```

This made **drawing screens** dramatically safer. You can almost never leave a stale loading spinner behind if your code literally says: `if (isLoading) return Spinner(); else return Content();`.

**There was just one massive catch:**

::: danger The Real Root Cause
To make screens predictable, modern frameworks turned UI code into **short-lived functions that run, describe the screen, and get thrown away** — dozens of times per second.

Because those functions vanish as soon as they finish, **your UI is no longer a safe place to keep data**.

Everything that feels messy about state management comes down to **5 practical problems** caused by that single design choice:

1. **Functions forget everything** — Local variables vanish on every rebuild, so frameworks hide them in fragile "secret slots" tied to widget order.
2. **Screen layout ≠ data sharing** — Visual nesting (`App -> Page -> Card -> Button`) rarely matches who actually needs the data.
3. **Widgets die when hidden; your data shouldn't** — Navigating back or scrolling offscreen destroys a widget and wipes its data.
4. **Updating 1 value re-runs too much** — Frameworks re-run big chunks of UI code and force you into copying objects (`copyWith`, `{...state}`) and optimization hooks (`useMemo`, `.select()`).
5. **UI builds are instant; the real world takes time** — Networks fail, users tap Back mid-request, and slow replies overwrite faster newer ones.
:::

Here is how those 5 problems forced every major state library to exist:

```mermaid
flowchart TD
    ROOT["Root Cause:<br/>UI functions run, draw, and vanish.<br/>They cannot safely own long-lived data."]

    ROOT --> P1["1. Functions forget local variables"]
    ROOT --> P2["2. Layout tree != sharing path"]
    ROOT --> P3["3. Hidden/closed UI loses data"]
    ROOT --> P4["4. One change re-runs big branches"]
    ROOT --> P5["5. Slow networks & overlapping clicks"]

    P1 --> S1["Framework workarounds:<br/>useState, StatefulWidget, keys"]
    P2 --> S2["Shared buckets & external stores:<br/>Context, Provider, Zustand, Riverpod"]
    P3 --> S3["Data living outside screens:<br/>Global stores & Query Caches"]
    P4 --> S4["Targeted updates:<br/>Immutable copies, Selectors, Signals, MobX"]
    P5 --> S5["Order & cache managers:<br/>Redux/BLoC & TanStack Query/fquery"]
```

Let's walk through each of those 5 problems one by one in plain language.

---

## 2. Problem 1: How Frameworks "Cheat" Just to Remember `count = 5`

Look at a simple counter in React or Flutter:

- In React, your component is a normal function (`function Counter() { ... }`). In JavaScript, every normal variable inside a function is destroyed the microsecond `return` runs.
- In Flutter, a `Widget` is a lightweight, read-only configuration object. When an animation plays at 60–120 frames per second, Flutter constructs and discards `Widget` objects constantly.

So how on earth does `count = 5` survive from one frame to the next?

**Both React and Flutter secretly cheat.** Behind your back, the framework maintains a **hidden, permanent tree** in memory alongside your UI code, and attaches your saved numbers to a **position on that hidden tree**:

```mermaid
flowchart TD
    subgraph REACT ["Behind the scenes in React"]
        direction TB
        RC["Your Counter() function<br/>Runs and disappears every render"] -->|"Returns UI description"| VD["What you want on screen"]
        FIB["Hidden live node in React's memory<br/>Attached to this exact spot in the tree"] -.->|"Calls"| RC
        FIB -->|"Keeps a numbered list of hooks"| H1["Slot #1: count = 5"]
        H1 -->|"Next call"| H2["Slot #2: name = 'Ada'"]
    end

    subgraph FLUTTER ["Behind the scenes in Flutter"]
        direction TB
        FW["Your Widget object<br/>Rebuilt & thrown away every frame"] -->|"Updates"| EL["Hidden Element object<br/>Stays alive at this spot in the tree"]
        EL -->|"Holds onto"| ST["Your State object (_count = 5)"]
        EL -->|"Controls"| RO["Pixels / Layout on screen"]
    end
```

Because your data is stored in hidden slots indexed by **order and screen position**, three weird rules immediately appear:

1. **Order becomes law**:
   In React, Hook #1 is `count` and Hook #2 is `name` purely because `useState(0)` was called first and `useState('Ada')` was called second. Put a `useState` inside an `if` check—where sometimes it runs and sometimes it doesn't—and Slot #2 shifts into Slot #1. Your app crashes or reads the wrong variable.
2. **Swap two items and their data swaps too**:
   In Flutter or React, if you reorder two text boxes in a list without giving each one a unique `key`, the hidden tree node at "Row 1" stays at "Row 1" — so the text the user typed into Item A suddenly appears inside Item B!
3. **Moving a widget resets it**:
   Move a widget from one parent layout to a different parent layout (for example, switching from a mobile `Column` layout to a tablet `Row` layout), and the framework thinks the old widget disappeared and a brand-new one was created — wiping its state back to zero (unless you use tricky `GlobalKey`s or move the data out of the UI tree completely).

---

## 3. Problem 2: Screen Layout ≠ Who Needs the Data

In React and Flutter, your files are nested according to **how boxes sit visually inside other boxes**:

```text
App
 └── NavigationShell
      ├── TopBar
      │    ├── SearchBox
      │    └── ProfileAvatar       <-- Needs: logged-in user + unread count
      ├── SideMenu
      │    └── PlanStatusBadge     <-- Needs: logged-in user + subscription tier
      └── FeedPage
           └── PostCard
                └── LikeButton     <-- Changes: post likes; needs: logged-in user
```

Notice the disconnect:

`NavigationShell`, `TopBar`, `SideMenu`, and `FeedPage` are **purely layout containers**. They do not care about user profiles or unread counts. Yet the `ProfileAvatar` (top-left), `SideMenu` (bottom-left), and `LikeButton` (deep inside the middle of the page) all need the **exact same data**.

```mermaid
flowchart TD
    subgraph SCREEN ["How Your UI Is Nested (For Layout)"]
        APP["App"] --> TOP["TopBar"]
        APP --> BODY["Page Body"]
        TOP --> AV["ProfileAvatar (Needs User)"]
        BODY --> LIST["PostList"]
        LIST --> CARD["PostCard"]
        CARD --> BTN["LikeButton (Updates Likes)"]
        APP --> POP["Popup Dialog / Modal<br/>(Rendered in a separate layer!)"]
    end

    subgraph DATA ["How Your Data Actually Connects"]
        USER(["Logged-in User"])
        LIKES(["Likes Count"])
    end

    USER -.->|"Needed here"| AV
    USER -.->|"Needed here too"| POP
    LIKES -.->|"Changed here"| BTN
    LIKES -.->|"Shown in badge"| TOP
```

Without a state management tool, you hit two painful dead ends:

### Dead End A: Passing Props Through Every Floor ("Prop Drilling")
To share `user` between `ProfileAvatar` and `LikeButton`, you move `user` up to `App`, then pass it down through 5 components (`App -> NavigationShell -> FeedPage -> PostList -> PostCard -> LikeButton`) that do not even use it. Adding one extra field means editing half a dozen innocent layout files.

### Dead End B: Built-in Shortcuts (`React.Context` / `InheritedWidget` / `Provider`)
Both React and Flutter provide a built-in tunnel (`React.Context` and `InheritedWidget`) so an ancestor widget can broadcast data downward without passing props manually.

That works nicely for things that **almost never change**, like app colors (`Theme`) or language (`Locale`). When you use it for **frequently changing app data**, three headaches show up fast:

1. **Popups, dialogs, and new pages fall outside the tunnel**:
   Dialogs, tooltips, and newly pushed routes often mount in a separate overlay layer at the top of the app — *outside* the page where you placed your `Provider` or `Context`. Open a confirmation dialog inside a checkout page and it suddenly crashes because it can't see the page's data (`ProviderNotFoundException` in Flutter, missing value in React).
2. **Too many updates trigger unrelated rebuilds**:
   Put `{ user, darkMode, notifications }` in one `React.Context`, and whenever `notifications` ticks from `2` to `3`, every component reading `darkMode` from that same context rebuilds unnecessarily.
3. **Nesting dozens of providers gets messy**:
   You end up wrapping your app in 15 layers of `<AuthProvider><CartProvider><SettingsProvider>...` and struggling whenever one provider needs data from another.

**What state libraries actually did here:** Tools like `Zustand`, `Redux`, `Jotai`, and `Riverpod` simply **took shared data out of the widget tree completely** and placed it in standalone containers. Any widget — even inside a popup dialog or a unit test with no UI — can grab just what it needs directly.

---

## 4. Problem 3: Widgets Die When Hidden; Data Must Survive

Even if only *one* screen uses a piece of data, **a framework destroys UI components the moment they aren't visible on screen**:

- User visits **Profile**, then navigates to **Settings**, then presses **Back**:
  The framework **destroyed** the Profile widget when you left, wiping its data. Coming back creates a brand-new empty screen that flashes a loading spinner all over again.
- User scrolls down a long feed (`ListView.builder` / `FlatList`):
  To save memory, the framework **destroys** cards as soon as they scroll off the top of the screen. Scroll back up and any local state inside that card is gone.
- User collapses an accordion or switches tabs (`if (showPanel) FilterPanel()`):
  Closing the panel erases everything inside it.

### The Classic Bug When Leaving a Screen Mid-Request

Compare what happens in **both React and Flutter** when a user navigates away *before* an API call finishes:

::: code-group

```tsx [React]
function UserProfile({ userId }: { userId: number }) {
  const [user, setUser] = useState<User | null>(null);

  useEffect(() => {
    let cancelled = false; // Forget this and you update a dead component

    fetchUser(userId).then((data) => {
      if (!cancelled) setUser(data);
    });

    return () => { cancelled = true; };
  }, [userId]);

  // Every time you navigate away and come back 2s later,
  // `user` is `null` again and the spinner flashes!
  if (!user) return <Spinner />;
  return <ProfileView user={user} />;
}
```

```dart [Flutter]
class _UserProfileState extends State<UserProfile> {
  User? _user;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await fetchUser(widget.userId);
    // Forget `mounted`? Crash: "setState() called after dispose()"!
    if (!mounted) return;
    setState(() => _user = data);
  }

  // Every time you pop this route and re-open it 2s later,
  // `_user` is `null` again and the spinner flashes!
  @override
  Widget build(BuildContext context) {
    if (_user == null) return const CircularProgressIndicator();
    return ProfileView(user: _user!);
  }
}
```

:::

Look at that timeline step by step:

```mermaid
sequenceDiagram
    actor User
    participant Screen as Profile Screen
    participant Server as Backend API

    User->>Screen: Opens Profile #42
    Note over Screen: Created fresh (user = null)
    Screen->>Server: Fetch /users/42 (takes 900ms)
    User->>Screen: Taps "Back" at 400ms
    Note over Screen: Framework destroys screen!<br/>Local variables wiped
    Server-->>Screen: Replies with user #42 at 900ms
    Note over Screen: Data thrown in the trash<br/>(or crashes app if unguarded)
    User->>Screen: Re-opens Profile #42 one second later
    Note over Screen: Created fresh again -> Spinner!
    Screen->>Server: Fires exact same request again!
```

And notice the trap when developers try to fix this with a naive global `Map`:

- **Keep data inside the screen** → vanishes on Back, flickers spinners, wastes API calls.
- **Keep data in a global object forever** → memory leak! Every user profile (`user/1` to `user/5000`) and search result stays stuck in RAM forever until the phone runs low on memory.

Real apps need data that **lives outside the screen**, stays cached for a reasonable window when users switch pages, and **cleans itself up** later when nobody is using it.

---

## 5. Problem 4: Changing One Number Re-runs Too Much Code

When `count` inside a parent changes from `4` to `5`, how does a framework like React or Flutter know *which exact text widget* on screen used `count`?

**By default, it doesn't.**

When you call `setState()`, the framework marks that whole component (and often its children) as dirty, **re-runs all of its build/render code from top to bottom**, and then compares the new tree against the old tree to figure out what changed.

```mermaid
flowchart LR
    subgraph REBUILD ["Default Top-Down Rebuilding (React / Standard Providers)"]
        direction TB
        C["1 value changes:<br/>cartCount = 3"] --> P["Re-run Parent component"]
        P --> CH["Re-run Sidebar, Filters,<br/>Product List, Footer..."]
        CH --> DF["Compare whole old tree vs new tree"]
        DF --> OUT["Finally change '2' to '3'<br/>inside the Cart Badge"]
    end

    subgraph DIRECT ["Direct Subscriptions (Signals / Selectors / MobX)"]
        direction TB
        SIG["cartCount changes: 2 -> 3"] -->|"Direct wire<br/>(Parents don't re-run at all!)"| BADGE["Update ONLY the Cart Badge text"]
    end
```

That "re-run top to bottom and compare afterward" design is the **sole reason** developers suddenly had to learn a giant bag of performance tricks and libraries:

### 1. Why You Keep Hearing "Don't Mutate! Copy Everything!" (`Immer`, `Freezed`, `Equatable`)
Suppose you have a todo list and do `todos.add(newTodo)`. If the framework checks *"did the `todos` list change?"* by checking whether it's the **same list object in memory**, the answer is **"No, it's the same list object!"** — and the screen **refuses to update**.

Checking every single item inside every list on every frame would be way too slow. So frameworks force a rule: **never edit objects in place; always build a brand-new copy** (`{ ...state, todos: [...state.todos, newTodo] }` or `state.copyWith(...)`). Libraries like **Immer** (JS) and **Freezed** (Dart) were invented purely to make copying nested data less painful.

### 2. Why `useMemo`, `useCallback`, `React.memo`, and `.select()` Exist
Every time a parent re-runs, lines like `onTap: () => open(item)` create a **brand-new function object in memory**. A child button sees a "new" `onTap` function, assumes its inputs changed, and rebuilds too — wasting CPU time.

So developers end up wrapping functions in `useCallback`, derived values in `useMemo`, or adding `.select((state) => state.cartCount)` so a widget only wakes up when the exact number it cares about changes.

### 3. Why **Signals** (`Solid`, `Preact Signals`, `MobX`, `ValueNotifier`) Caught Fire
Another group of library authors asked: *"Why re-run the whole parent at all?"*

Instead of rebuilding whole branches and diffing trees afterward, **Signals / Observables** wrap single values in tiny tracked boxes. When a `CartBadge` reads `cartCount.value`, the box silently writes down *"CartBadge depends on me."* When `cartCount.value` becomes `3`, **only `CartBadge` updates** — skipping the parent, sidebar, and product list completely.

---

## 6. Problem 5: Slow Networks, Overlapping Clicks, and Server Data

`"Screen = render(state)"` assumes everything happens **instantly in one smooth snapshot**. Real apps live over **time**, where three nasty bugs show up together:

### Bug A: Functions Holding Old Values ("Stale Closures")
Suppose your screen runs at `t = 0s` when `count = 0`, and creates a delayed timer or async function that finishes 3 seconds later and runs `setCount(count + 1)`. Meanwhile, the user clicked the button 4 times (`count` is now `4`).

When that 3-second timer finally wakes up, it is still holding a frozen memory of `count = 0` from 3 seconds ago — so it sets `count = 1`, **silently erasing 3 user clicks**.

### Bug B: Slow API Replies Overwriting Faster Newer Ones
Suppose a user types `"f"` → `"fl"` → `"flu"` into a search bar:

```mermaid
sequenceDiagram
    actor User
    participant UI as Search Box
    participant API as Server

    User->>UI: Types "f"
    UI->>API: Request #1 search="f" (Slow: 600ms)
    User->>UI: Types "fl"
    UI->>API: Request #2 search="fl" (Medium: 350ms)
    User->>UI: Types "flu"
    UI->>API: Request #3 search="flu" (Fast: 120ms)

    API-->>UI: Reply #3 arrives FIRST ("Flutter", "Fluid")
    Note over UI: Screen looks right for a split second!
    API-->>UI: Reply #2 arrives next
    API-->>UI: Reply #1 arrives LAST ("Food", "Fish")
    Note over UI: Search box says "flu",<br/>but screen shows results for "f"!
```

Basic `useEffect` or `StatefulWidget` code has no built-in way to cancel old requests or ignore outdated answers. To solve overlapping clicks and request races cleanly, libraries like **Redux**, **Redux-Saga**, and **Flutter BLoC** moved business workflows *out* of the UI into explicit **Event Pipelines** (`User typed -> cancel previous search -> fetch -> emit results`).

### Bug C: Treating API Data Like Local UI Variables
For years, teams stuffed **everything** into one giant `Redux`, `Provider`, or `BLoC` store:
- *"Is the sidebar open?"* (local app data)
- *"The list of 50 orders from our server"* (remote server data)

Eventually, developers realized those two things behave **nothing alike**:

| | Your App's Own Data (UI / Local State) | Data From a Server (Remote / Cached State) |
| :--- | :--- | :--- |
| **Who owns it?** | Only your app on this device | Another computer (your backend, shared by everyone) |
| **Speed & reliability** | Instant (`0ms`), never drops internet | Slow, can fail or time out randomly |
| **Staleness** | Always right the instant you change it | Could already be outdated 1 second after downloading |
| **Who wants it?** | Usually 1 screen or shared app setting | Often 4 different widgets on 3 different screens |

Look at what actually has to happen for just *one* API call to feel smooth in a real app:

```mermaid
stateDiagram-v2
    [*] --> FirstLoading: Screen opens (show spinner)
    FirstLoading --> Ready: Data arrives (mark fresh)
    FirstLoading --> Retrying: Wi-Fi hiccup (wait & retry)
    Retrying --> FirstLoading: Retry attempt
    Retrying --> ErrorScreen: Failed after 3 tries

    Ready --> Outdated: Freshness window ends
    Outdated --> UpdatingSilently: User visits screen again<br/>(Keep showing old data, NO spinner!)
    UpdatingSilently --> Ready: New data swapped in smoothly

    Ready --> WaitingToCleanup: User leaves screen
    Outdated --> WaitingToCleanup: User leaves screen
    WaitingToCleanup --> Outdated: User comes back within 5 mins<br/>(Instant load!)
    WaitingToCleanup --> Deleted: Unused for 5 mins (free RAM)
    Deleted --> [*]
```

Trying to build all of that — loading vs. background refreshing, deduplicating 2 widgets asking for the same user, automatic retries, cancelling on logout, optimistic instant updates that roll back if the server fails, and cleaning up unused memory — inside basic `Redux`, `Provider`, or `BLoC` classes is why apps ended up with **hundreds of lines of `isLoading`, `isRefreshing`, `errorMessage`, and manual `Timer` boilerplate** per feature.

That is why dedicated **Server / Query Cache libraries** (`TanStack Query`, `SWR`, `RTK Query`, `fquery`) were invented: they take remote caching *completely out* of your general state management store.

---

## 7. Cheat Sheet: Why Different Libraries Exist (and Which Problem Each One Solves)

Now the crowded ecosystem makes total sense. Each category of library solves **a specific piece of the puzzle**:

| Library Type | Examples (React & Flutter) | The Problem It Solves | What It Still Doesn't Solve Well |
| :--- | :--- | :--- | :--- |
| **Built-in Local State** | `useState`, `StatefulWidget` | Quick UI values on one single screen (form text, tab index, open/closed toggle). | Disappears when hidden or popped; cannot share cleanly across distant widgets. |
| **Built-in Tree Tunnels** | `React.Context`, `InheritedWidget`, `Provider` | Passes rarely changing settings (`Theme`, `Locale`) down without passing props floor by floor. | Breaks when popups/dialogs open outside that tree branch; updates can rebuild too many children. |
| **Shared Stores & Atoms** | `Zustand`, `Jotai`, `Riverpod` | Pulls shared data *outside* the widget tree so any screen or dialog can read only the fields it cares about. | You still have to build caching, background refreshes, retries, and stale-data cleanup yourself for API calls. |
| **Live Signals / Observables** | `Signals`, `MobX`, `ValueNotifier`, `GetX` | Avoids rebuilding parent widgets altogether—only the tiny text/icon using a changing value updates. | Less strict structure for complex multi-step workflows or time-travel debugging. |
| **Event & Step Machines** | `Redux`, `BLoC`, `XState` | Keeps complex workflows (`Submit -> Validate -> Upload -> Succeed/Cancel`) strict, ordered, and easy to trace in logs. | Verbose boilerplate if used for simple toggles or basic API caching. |
| **Query Caches** | `TanStack Query`, `SWR`, `fquery` | Manages data living on a server: sharing requests, retrying errors, refreshing silently without spinners, and auto-cleaning old cache memory. | Overkill for simple local UI state like "is this dropdown open?". |

### A Simple Rule of Thumb

```mermaid
flowchart TD
    Q{"Where does this piece<br/>of data belong?"}

    Q -->|"Only one widget cares<br/>(text input, toggle, animation)"| A1["Keep it local<br/>useState / StatefulWidget"]
    Q -->|"App data shared across screens<br/>(theme, cart, wizard step)"| A2["Keep it in an outside Store / Signals<br/>Zustand, Jotai, Riverpod, Signals"]
    Q -->|"Complex step-by-step rules<br/>(strict order, undo, cancel rules)"| A3["Use an Event / State Machine<br/>BLoC, Redux, XState"]
    Q -->|"Lives on a server or database<br/>(users, feeds, search results)"| A4["Use a Query Cache<br/>TanStack Query, SWR, fquery"]
```

---

## 8. The Bottom Line

1. **Nothing is "broken" about React or Flutter** — making UI a fresh function of data solved far worse bugs than it created.
2. **State management exists because visual UI trees are terrible databases.** Components get created, hidden, moved, and destroyed to match what is on screen — not to preserve your app's memory.
3. **Most headaches shrink instantly once you split state by job:** keep UI toggles local inside widgets, keep shared app rules in a clean store outside the UI tree, and let a query cache handle everything coming over the network.
