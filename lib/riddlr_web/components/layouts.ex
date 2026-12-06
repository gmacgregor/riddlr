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

  @short_description "Kriddle is the internet’s favourite multiplayer riddle game. Think fast, type fast, win points and show off your riddle-solving skills."

  @description "#{@short_description} Take a break from the hellscape of social media and join the fun. Play Kriddle with your friends and family, or challenge strangers to see who can solve riddles the fastest!"

  @doc """
  Returns the site description, used by the meta description tag and the
  JSON-LD.
  """
  @spec description() :: String.t()
  def description, do: @description

  @doc """
  Returns the short site description for link previews. Social apps cut
  text at about 150 to 200 characters, so `description/0` is too long.
  """
  @spec short_description() :: String.t()
  def short_description, do: @short_description

  @doc """
  Renders the Open Graph and Twitter card tags that social apps read to build
  a link preview: title, short text and a 1200×630 card image.

  Apps fetch the image from their own servers, so its URL must be absolute.
  The page URL drops the query string, so tracking tags do not split one
  page into many.
  X reads `og:*` for the title, text and image, so it needs only the card
  type and the image alt text.

  ## Examples

      <.social_meta title={assigns[:page_title]} conn={assigns[:conn]} />
  """
  attr :title, :string, default: nil, doc: "the page title; the brand when nil"

  attr :conn, Plug.Conn,
    default: nil,
    doc: "the request, for the page URL; no URL tags when nil"

  # The card image, priv/static/images/og-image.png, is a screenshot of
  # og-image.svg next to it. Rebuild it after an edit with:
  #
  #   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  #     --headless --hide-scrollbars --window-size=1200,630 \
  #     --virtual-time-budget=5000 \
  #     --screenshot=priv/static/images/og-image.png \
  #     priv/static/images/og-image.svg
  @spec social_meta(map()) :: Phoenix.LiveView.Rendered.t()
  def social_meta(assigns) do
    brand = GameCopy.brand()

    assigns =
      assigns
      |> assign(:brand, brand)
      |> assign(:title, assigns.title || brand)
      |> assign(:url, assigns.conn && Phoenix.Controller.current_url(assigns.conn, %{}))
      |> assign(:description, @short_description)
      |> assign(:image, url(~p"/images/og-image.png"))
      |> assign(:image_alt, "#{brand}: the multiplayer riddle game")

    ~H"""
    <meta property="og:type" content="website" />
    <meta property="og:site_name" content={@brand} />
    <meta property="og:locale" content="en_CA" />
    <meta property="og:title" content={@title} />
    <meta :if={@url} property="og:url" content={@url} />
    <link :if={@url} rel="canonical" href={@url} />
    <meta property="og:description" content={@description} />
    <meta property="og:image" content={@image} />
    <meta property="og:image:type" content="image/png" />
    <meta property="og:image:width" content="1200" />
    <meta property="og:image:height" content="630" />
    <meta property="og:image:alt" content={@image_alt} />
    <meta name="twitter:card" content="summary_large_image" />
    <meta name="twitter:image:alt" content={@image_alt} />
    """
  end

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
      <.winter />
    </header>
    """
  end

  # Winter dress for the topbar: a lumpy snow cap along its bottom edge,
  # icicles and a sagging string of Christmas lights hung under it. All three
  # repeat across the page. They hang over the top of it, in a layer under
  # `main`, so the page (a rosette, a card) paints over them. Snow and
  # icicles are SVG patterns; the lights are drawn tile by tile, so each
  # bulb can blink on its own beat. Enough tiles to cover a wide screen.
  # `data-tips` lists the icicle tips in one tile, as x:y in px, for the
  # drops `assets/js/drips.js` lets fall into `#winter-drips`.
  @winter_tile 240
  @winter_tiles 16
  # The icicles repeat every 720px, three snow tiles, so the eye can't catch
  # the repeat. Their sizes are random but fixed: drawn from a hash at
  # compile time, so every page and every render shows the same row. Most
  # are stout and short, a few hang long, and some are spindly.
  @winter_ice_tile 720
  @winter_ice (for i <- 0..21 do
                 # A number from 0 to 1 for each of the icicle's traits.
                 draw = &(:erlang.phash2({:icicle, i, &1}, 1000) / 1000)
                 x = Float.round(i * 32.7 + 8 + draw.(:x) * 14, 1)
                 lean = Float.round((draw.(:lean) - 0.5) * 5, 1)

                 # About one in three is spindly: thin, long and fine at the tip.
                 if draw.(:spindly) < 0.33 do
                   len = 38 + 24 * draw.(:len)
                   {x, Float.round(2 + draw.(:w) * 1.5, 1), Float.round(len, 1), lean, 0.9}
                 else
                   len = 18 + 46 * :math.pow(draw.(:len), 1.8)

                   {x, Float.round(4 + draw.(:w) * 4 + len * 0.04, 1), Float.round(len, 1), lean,
                    Float.round(1.6 + draw.(:tip) * 1.2, 1)}
                 end
               end)

  @winter_snow_top "M0 4.5 Q15 -0.5 30 4 Q50 -1.5 70 3.5 Q95 -1 120 4.5 Q140 0 160 3.5 Q185 -1.5 205 4 Q222 1 240 4.5"
  @winter_snow_bot "Q228 12 214 9.5 L206 9.5 q-5 7 -10 0 Q180 12 164 9.5 Q150 11.5 136 9.5 L128 9.5 " <>
                     "q-4 5 -8 0 Q100 12.5 82 9.5 L72 9.5 q-5 8 -10 0 Q44 12 28 9.5 Q14 11.5 0 9.5"
  @winter_specks [
    {30, 7},
    {78, 6.5},
    {110, 7.5},
    {150, 6.5},
    {190, 7.5},
    {226, 6.5},
    {52, 6},
    {172, 5.5}
  ]
  # Each bulb: x and y on the wire and its colour (1-6). The wire droops
  # from 4 to 15 and back, twice a tile.
  @winter_bulbs [{30, 12.3, 1}, {60, 15, 2}, {90, 12.3, 3}] ++
                  [{150, 12.3, 4}, {180, 15, 5}, {210, 12.3, 6}]

  @spec winter(map()) :: Phoenix.LiveView.Rendered.t()
  defp winter(assigns) do
    assigns =
      assign(assigns,
        tile: @winter_tile,
        ice_tile: @winter_ice_tile,
        tiles: Enum.map(0..(@winter_tiles - 1), &(&1 * @winter_tile)),
        snow_fill: "#{@winter_snow_top} L240 9.5 #{@winter_snow_bot} Z",
        snow_line: @winter_snow_top,
        specks: Enum.with_index(@winter_specks),
        icicles: Enum.map(@winter_ice, &icicle/1),
        tips:
          Enum.map_join(@winter_ice, " ", fn {x, _w, len, lean, _r} -> "#{x + lean}:#{len}" end),
        bulbs: Enum.with_index(@winter_bulbs)
      )

    ~H"""
    <div class="rg-winter" aria-hidden="true" data-tile={@ice_tile} data-tips={@tips}>
      <svg class="rg-winter__ice" focusable="false">
        <defs>
          <pattern id="rg-winter-ice" width={@ice_tile} height="68" patternUnits="userSpaceOnUse">
            <g :for={{body, gleam} <- @icicles}>
              <path class="rg-winter__icicle" d={body} />
              <path :if={gleam} class="rg-winter__gleam" d={gleam} />
            </g>
          </pattern>
        </defs>
        <rect width="100%" height="100%" fill="url(#rg-winter-ice)" />
      </svg>
      <svg class="rg-winter__snow" focusable="false">
        <defs>
          <pattern id="rg-winter-snow" width={@tile} height="18" patternUnits="userSpaceOnUse">
            <g transform="translate(0 2)">
              <path class="rg-winter__shade" d={@snow_fill} transform="translate(0 2)" />
              <path class="rg-winter__cap" d={@snow_fill} />
              <circle
                :for={{{x, y}, i} <- @specks}
                class={["rg-winter__speck", rem(i, 2) == 1 && "rg-winter__speck--blue"]}
                cx={x}
                cy={y}
                r={if rem(i, 3) == 2, do: 1.3, else: 1}
              />
              <path class="rg-winter__edge" d={@snow_line} />
            </g>
          </pattern>
        </defs>
        <rect width="100%" height="100%" fill="url(#rg-winter-snow)" />
      </svg>
      <svg class="rg-winter__lights" focusable="false">
        <g :for={{x0, t} <- Enum.with_index(@tiles)} transform={"translate(#{x0} 0)"}>
          <path class="rg-winter__wire" d="M0 4 Q60 26 120 4 Q180 26 240 4" />
          <g
            :for={{{x, y, colour}, i} <- @bulbs}
            class={["rg-winter__bulb", "rg-winter__bulb--#{colour}"]}
            style={blink(t, i)}
            transform={"translate(#{x} #{y})"}
          >
            <circle class="rg-winter__glow" cy="12" r="11" />
            <rect class="rg-winter__sock" x="-2.8" y="-1" width="5.6" height="5" rx="1.2" />
            <path class="rg-winter__glass" d="M-3.8 4 C-6.6 10 -5 16 0 19.5 C5 16 6.6 10 3.8 4 Z" />
            <path class="rg-winter__gleam" d="M-2.6 7.5 Q-3.4 11.5 -1.6 13.5" />
          </g>
        </g>
      </svg>
      <div id="winter-drips" class="rg-winter__drips" phx-update="ignore"></div>
    </div>
    """
  end

  # How bulb i of tile t blinks: slowly, each on its own beat (3 to 7s) and
  # from its own start, so the string never blinks in step. About one in
  # three burns dim (--lit under 1). Random-looking, but the same on every
  # render.
  @spec blink(non_neg_integer(), non_neg_integer()) :: String.t()
  defp blink(t, i) do
    beat = :erlang.phash2({:beat, t, i}, 4000)
    start = :erlang.phash2({:start, t, i}, 7000)
    dim = :erlang.phash2({:dim, t, i}, 100)
    lit = if dim < 33, do: 0.5 + dim / 165, else: 1
    "--beat: #{3000 + beat}ms; --d: -#{start}ms; --lit: #{lit}"
  end

  # One icicle as SVG path data: hung from the top at x, w either side of it
  # and len long, its tip pushed lean px aside and rounded off to a drip of
  # radius r. A long one gets a gleam down its left side.
  @spec icicle({number(), number(), number(), number(), number()}) ::
          {String.t(), String.t() | nil}
  defp icicle({x, w, len, lean, r}) do
    tip = x + lean
    neck = len - r
    n = &:erlang.float_to_binary(&1 / 1, decimals: 1)

    body =
      "M#{n.(x - w)} 0 C#{n.(x - w)} #{n.(len * 0.35)} #{n.(tip - r * 1.3)} #{n.(len * 0.6)} " <>
        "#{n.(tip - r)} #{n.(neck)} A#{n.(r)} #{n.(r)} 0 0 0 #{n.(tip + r)} #{n.(neck)} " <>
        "C#{n.(tip + r * 1.4)} #{n.(len * 0.55)} #{n.(x + w)} #{n.(len * 0.3)} #{n.(x + w)} 0"

    gleam =
      if len >= 40,
        do:
          "M#{n.(x - w * 0.4)} 7 Q#{n.(x - w * 0.3 + lean * 0.3)} #{n.(len * 0.3)} #{n.(tip - r * 0.4)} #{n.(len * 0.55)}"

    {body, gleam}
  end

  # The logo: a doodled K in four loose pieces with a soft shadow and pen
  # ticks off its top corner, a Santa hat pulled down to the left on top,
  # then the game's name in hand lettering. Each K piece (the hat with the
  # bar) and each letter can hop on hover; `--i` staggers the hop so the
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
            <g class="rg-brand__hat rg-brand__piece" style="--i: 0">
              <g transform="rotate(-9 60 0)">
                <path
                  class="rg-brand__hat-body"
                  d="M-2,10 C30,-6 100,-14 140,-4 C120,-40 100,-70 66,-76 C30,-80 -10,-62 -32,-38 C-10,-46 12,-44 22,-30 C12,-14 4,-4 -2,10 Z"
                />
                <path class="rg-brand__hat-fold" d="M24,-32 C38,-52 52,-66 64,-72" />
                <path
                  class="rg-brand__hat-fur"
                  d="M-18,16 C30,-2 100,-12 150,-6 C158,4 158,18 150,26 C100,20 30,30 -14,44 C-24,36 -26,24 -18,16 Z"
                />
                <circle class="rg-brand__hat-fur" cx="-38" cy="-34" r="16" />
              </g>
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
