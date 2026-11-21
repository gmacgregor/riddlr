defmodule RiddlrWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use RiddlrWeb, :html

  alias RiddlrWeb.GameComponents
  alias RiddlrWeb.GameCopy
  alias RiddlrWeb.Theme

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @description "Kriddle is undoubtedly the internet’s favourite multiplayer riddle game. You’ve got to think fast and type fast to win points and show off your riddle-solving skills. Take a break from the hellscape of social media and join the fun. Play Kriddle with your friends and family, or challenge strangers to see who can solve riddles the fastest!"

  @doc """
  Returns the site description, used by the meta description tag and the
  JSON-LD.
  """
  @spec description() :: String.t()
  def description, do: @description

  @doc """
  Renders a JSON-LD script tag that tells search engines what Kriddle is:
  a `WebSite` and a free, multiplayer, browser `VideoGame`.

  The CSP `script-src` does not block it: browsers never run a
  `application/ld+json` script.

  ## Examples

      <.structured_data />
  """
  @spec structured_data(map()) :: Phoenix.LiveView.Rendered.t()
  def structured_data(assigns) do
    assigns = assign(assigns, :json, structured_data_json())

    ~H"""
    <script type="application/ld+json">
      <%= raw(@json) %>
    </script>
    """
  end

  # `escape: :html_safe` escapes `<`, `>` and `/`, so no text in the data can
  # close the script tag early.
  @spec structured_data_json() :: String.t()
  defp structured_data_json do
    home = url(~p"/")
    logo = url(~p"/images/android-chrome-512x512.png")

    Jason.encode!(
      %{
        "@context" => "https://schema.org",
        "@graph" => [
          %{
            "@type" => "WebSite",
            "@id" => home <> "#website",
            "name" => "Kriddle",
            "url" => home,
            "description" => @description,
            "inLanguage" => "en"
          },
          %{
            "@type" => "VideoGame",
            "@id" => home <> "#game",
            "name" => "Kriddle",
            "url" => home,
            "image" => logo,
            "description" => @description,
            "genre" => ["Puzzle", "Trivia", "Word game"],
            "playMode" => "MultiPlayer",
            "gamePlatform" => "Web browser",
            "applicationCategory" => "GameApplication",
            "operatingSystem" => "Any",
            "inLanguage" => "en",
            "isAccessibleForFree" => true,
            "isPartOf" => %{"@id" => home <> "#website"}
          }
        ]
      },
      escape: :html_safe
    )
  end

  @doc """
  Renders the shell for every screen outside admin: the player screens
  (Home, Lobby, Play, Results) and the account screens.

  A full-height grid with the topbar on top and a scrolling `main` below.
  Styled by `assets/css/game.css`.

  ## Examples

      <Layouts.game flash={@flash} current_scope={@current_scope} theme={@theme}>
        <h1>Content</h1>
      </Layouts.game>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  attr :theme, :string,
    required: true,
    doc: "the colour mode, checked in the topbar switch (see `RiddlrWeb.Theme`)"

  attr :locked, :boolean,
    default: false,
    doc: "stops `main` scrolling, for screens that scroll their own parts (Play)"

  slot :inner_block, required: true

  @spec game(map()) :: Phoenix.LiveView.Rendered.t()
  def game(assigns) do
    ~H"""
    <div class="rg-app">
      <.topbar current_scope={@current_scope} theme={@theme} />

      <main class={["rg-main", @locked && "is-locked"]}>
        {render_slot(@inner_block)}
      </main>

      <.flash_group flash={@flash} />
    </div>
    """
  end

  # The topbar: brand mark, an empty middle that pushes the controls right,
  # and the account controls. The admin has its own frozen copy in
  # `RiddlrWeb.AdminComponents`.
  attr :current_scope, :map, default: nil
  attr :theme, :string, required: true

  @spec topbar(map()) :: Phoenix.LiveView.Rendered.t()
  defp topbar(assigns) do
    ~H"""
    <header class="rg-topbar">
      <div class="rg-topbar__in">
        <.link id="topbar-brand" navigate={~p"/"} class="rg-brand" aria-label="Riddlr home">
          <.brand_mark />
        </.link>
        <div class="rg-topbar__mid"></div>
        <.theme_switch theme={@theme} />
        <.topbar_account current_scope={@current_scope} />
      </div>
    </header>
    """
  end

  # The logo: a doodled K in four loose pieces with a soft shadow and pen
  # ticks off its top corner, then the game's name in hand lettering. Each
  # K piece and each letter can hop on hover; `--i` staggers the hop so the
  # wave runs across the K and on through the word. The shadow sits outside
  # the pieces, so a hopping piece lifts off it. The page shows one topbar,
  # so the `id`s in `defs` do not clash.
  @spec brand_mark(map()) :: Phoenix.LiveView.Rendered.t()
  defp brand_mark(assigns) do
    assigns = assign(assigns, :letters, Enum.with_index(String.graphemes(GameCopy.brand()), 4))

    ~H"""
    <span class="rg-brand__mark" aria-hidden="true">
      <svg class="rg-brand__k" viewBox="-24 -32 312 300" focusable="false">
        <defs>
          <filter id="rg-brand-soften" x="-10%" y="-10%" width="120%" height="120%">
            <feGaussianBlur stdDeviation="1.6" />
          </filter>
          <path id="rg-brand-k-bar" d="M2,3 Q19,-1 37,2 Q40,92 38,181 Q19,169 1,155 Q-1,79 2,3 Z" />
          <path id="rg-brand-k-arm" d="M70,2 Q133,-1 195,1 Q133,58 70,114 Q68,58 70,2 Z" />
          <path
            id="rg-brand-k-low"
            d="M70,151 Q94,131 118,108 Q156,151 191,195 Q158,220 124,244 Q96,225 69,204 Q71,178 70,151 Z"
          />
          <path
            id="rg-brand-k-leg"
            d="M241,2 Q245,1 248,2 Q250,78 247,153 Q234,165 219,175 Q181,131 144,86 Q193,43 241,2 Z"
          />
        </defs>
        <g transform="rotate(-3 124 122)">
          <g class="rg-brand__tip">
            <g class="rg-brand__shadow" filter="url(#rg-brand-soften)">
              <use href="#rg-brand-k-bar" />
              <use href="#rg-brand-k-arm" />
              <use href="#rg-brand-k-low" />
              <use href="#rg-brand-k-leg" />
            </g>
            <g class="rg-brand__piece" style="--i: 0">
              <use href="#rg-brand-k-bar" />
              <path class="rg-brand__gleam" d="M13,16 Q11,78 13,142" />
            </g>
            <g class="rg-brand__piece" style="--i: 1">
              <use href="#rg-brand-k-arm" />
              <path class="rg-brand__gleam" d="M83,18 Q81,48 83,78" />
            </g>
            <g class="rg-brand__piece" style="--i: 2">
              <use href="#rg-brand-k-low" />
            </g>
            <g class="rg-brand__piece" style="--i: 3">
              <use href="#rg-brand-k-leg" />
              <path class="rg-brand__gleam" d="M231,24 Q236,22 236,28" />
            </g>
            <path class="rg-brand__ticks" d="M258,16 L276,9 M252,-6 L264,-20 M238,-12 L240,-27" />
          </g>
        </g>
      </svg>
      <span class="rg-brand__word">
        <span :for={{letter, i} <- @letters} class="rg-brand__l" style={"--i: #{i}"}>{letter}</span>
      </span>
    </span>
    """
  end

  # The colour mode switch: a doodled eye, open for light and shut for dark.
  # Each press flips the mode (see `assets/js/app.js`): JS sets `data-theme`
  # on <html>, writes the `theme` cookie and sets the `theme-color` meta, so
  # it works mid-game with no server round trip. The one SVG holds both
  # drawings and CSS shows the one that matches <html data-theme>, so the eye
  # never goes stale. Each drawing carries the button label and browser bar
  # colour for its mode, which JS copies onto the page.
  # `phx-update="ignore"` keeps LiveView from undoing the player's pick.
  attr :theme, :string, required: true

  @spec theme_switch(map()) :: Phoenix.LiveView.Rendered.t()
  defp theme_switch(assigns) do
    ~H"""
    <button
      id="theme-switch"
      type="button"
      class="rg-theme"
      aria-label={theme_switch_label(@theme)}
      phx-update="ignore"
    >
      <svg class="rg-theme__eye" viewBox="0 0 40 30" aria-hidden="true" focusable="false">
        <g
          class="rg-theme__eye--light"
          data-theme-icon="light"
          data-label={theme_switch_label("light")}
          data-color={Theme.theme_color("light")}
        >
          <path d="M3 15.5 C9.5 4.5 30 4 37.2 14.6 C30.5 26 10 26.5 3 15.5 Z" />
          <circle cx="20.2" cy="15.2" r="6.2" />
          <circle class="rg-theme__pupil" cx="20.4" cy="15.4" r="2.7" />
          <circle class="rg-theme__glint" cx="21.6" cy="14" r="1" />
          <path d="M8.5 9.6 L5.3 5 M13.4 6.6 L11.8 1.4 M20 5.6 L20.2 0.6 M26.6 6.7 L28.4 1.6 M31.7 9.8 L35 5.4" />
        </g>
        <g
          class="rg-theme__eye--dark"
          data-theme-icon="dark"
          data-label={theme_switch_label("dark")}
          data-color={Theme.theme_color("dark")}
        >
          <path d="M3 13 C9.5 22.5 30 23 37.2 12.8" />
          <path d="M8.6 18.4 L5.8 23.2 M13.6 20.4 L12.2 25.6 M20 21.4 L20.2 26.6 M26.6 20.6 L28.2 25.8 M31.6 18.4 L34.8 22.8" />
        </g>
      </svg>
    </button>
    """
  end

  @spec theme_switch_label(Theme.t()) :: String.t()
  defp theme_switch_label(theme) do
    "Colour mode: #{Theme.label(theme)}. Switch to #{Theme.label(Theme.next(theme))}"
  end

  attr :current_scope, :map, default: nil

  @spec topbar_account(map()) :: Phoenix.LiveView.Rendered.t()
  defp topbar_account(assigns) do
    ~H"""
    <nav class="rg-topbar__account" aria-label="Account">
      <%= if user = @current_scope && @current_scope.user do %>
        <.link id="topbar-me-chip" navigate={~p"/profile"} class="rg-me-chip">
          <GameComponents.tile
            initial={GameComponents.initial(user.username)}
            tone={GameComponents.tone(user.username, user.username)}
            size="sm"
          />
          <span class="rg-me-chip__text">
            <span class="rg-me-chip__name">{user.username}</span>
          </span>
        </.link>
        <.link id="topbar-log-out" href={~p"/users/log-out"} method="delete" class="rg-link-btn">
          Log out
        </.link>
      <% else %>
        <.link id="topbar-log-in" navigate={~p"/users/log-in"} class="rg-link-btn">Log in</.link>
        <span class="rg-topbar__or">or</span>
        <.link id="topbar-sign-up" navigate={~p"/users/register"} class="rg-link-btn">
          Sign up
        </.link>
      <% end %>
    </nav>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} class="rg-flash-group" aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <%!-- <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="rg-icon--xs rg-icon--spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="rg-icon--xs rg-icon--spin" />
      </.flash> --%>
    </div>
    """
  end
end
