defmodule RiddlrWeb.SocialMetaTest do
  use RiddlrWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  defp meta(html, attr, name) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(~s(meta[#{attr}="#{name}"]))
    |> LazyHTML.attribute("content")
  end

  test "the home page links a large card image by absolute URL", %{conn: conn} do
    html = conn |> get(~p"/") |> html_response(200)

    assert [image] = meta(html, "property", "og:image")
    assert image == url(~p"/images/og-image.png")
    assert meta(html, "name", "twitter:card") == ["summary_large_image"]
  end

  test "the card image is a 1200×630 PNG", %{conn: conn} do
    body = conn |> get(~p"/images/og-image.png") |> response(200)

    assert <<0x89, "PNG", _::binary-size(12), width::32, height::32, _::binary>> = body
    assert {width, height} == {1200, 630}
  end

  test "the card title follows the page title", %{conn: conn} do
    html = conn |> get(~p"/info") |> html_response(200)

    assert meta(html, "property", "og:title") == ["Info"]
  end

  test "the card title falls back to the brand" do
    html = render_component(&RiddlrWeb.Layouts.social_meta/1, title: nil)

    assert html =~ ~s(property="og:title" content="Kriddle")
    refute html =~ "og:url"
  end

  test "the card and canonical link point at the page, without query", %{conn: conn} do
    html = conn |> get("/info?utm_source=x") |> html_response(200)

    assert meta(html, "property", "og:url") == [url(~p"/info")]
    assert has_selector?(html, ~s(link[rel="canonical"][href="#{url(~p"/info")}"]))
  end
end
