defmodule RiddlrWeb.Admin.RiddleLive.FormComponentTest do
  use RiddlrWeb.ConnCase
  use Oban.Testing, repo: Riddlr.Repo
  import Phoenix.LiveViewTest
  import Ecto.Query

  # Fixed instants in summer, away from a DST change: a date the form reads in
  # Eastern time could otherwise land in an hour that happens twice.
  @future ~U[2099-06-15 16:00:00Z]
  @season_select ~s(#riddle-form select[name="riddle[season_id]"])
  alias Riddlr.AccountsFixtures
  alias Riddlr.GamesFixtures

  setup do
    admin = AccountsFixtures.user_fixture(%{role: :editor})
    %{admin: admin}
  end

  describe "Form validation" do
    test "validates required fields", %{conn: conn, admin: admin} do
      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles")

      index_live |> element("a[href='/admin/riddles/new']") |> render_click()
      assert_patch(index_live, ~p"/admin/riddles/new")
      assert has_element?(index_live, "#riddle-form")

      # Submit empty form
      index_live
      |> form("#riddle-form", riddle: %{name: ""})
      |> render_change()

      assert has_element?(index_live, "#riddle-form [name='riddle[name]'][aria-invalid]")
    end

    test "validates solve_time minimum", %{conn: conn, admin: admin} do
      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles")

      index_live |> element("a[href='/admin/riddles/new']") |> render_click()

      index_live
      |> form("#riddle-form", riddle: %{solve_time: 0})
      |> render_change()

      assert has_element?(index_live, "#riddle-form [name='riddle[solve_time]'][aria-invalid]")
    end
  end

  describe "Generated name" do
    test "new form opens with a generated name", %{conn: conn, admin: admin} do
      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles/new")

      name = form_name(index_live)

      assert name in Riddlr.Games.RiddleName.all()
    end

    test "edit form keeps the riddle's own name", %{conn: conn, admin: admin} do
      riddle = GamesFixtures.riddle_fixture(%{name: "My Own Name"})
      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles/#{riddle}/edit")

      assert form_name(index_live) == "My Own Name"
    end

    test "dice button keeps the default category", %{conn: conn, admin: admin} do
      logic =
        Riddlr.Repo.get_by(Riddlr.Games.Category, name: "logic") ||
          Riddlr.Repo.insert!(%Riddlr.Games.Category{name: "logic"})

      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles/new")

      index_live |> element("#generate-riddle-name") |> render_click()

      assert has_element?(
               index_live,
               ~s(#riddle-form select[name="riddle[category_id]"] option[value="#{logic.id}"][selected])
             )
    end

    test "dice button swaps in a new name and keeps other fields", %{
      conn: conn,
      admin: admin
    } do
      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles/new")

      index_live
      |> form("#riddle-form",
        riddle: %{
          name: "Typed Name",
          description: "Keep me",
          answers: "first answer\nsecond answer",
          live_date: "2030-01-15T09:30"
        }
      )
      |> render_change()

      html = index_live |> element("#generate-riddle-name") |> render_click()

      assert form_name(index_live) in Riddlr.Games.RiddleName.all()
      assert html =~ "Keep me"
      assert html =~ "first answer\nsecond answer"
      assert html =~ ~s(value="2030-01-15T09:30:00")
    end
  end

  defp form_name(live_view) do
    live_view
    |> element("#riddle-form input[name='riddle[name]']")
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.attribute("value")
    |> List.first()
  end

  describe "Season" do
    setup do
      Riddlr.Clock.Frozen.freeze(~U[2030-06-15 12:00:00Z])

      %{
        past: GamesFixtures.season_fixture(%{starts_on: ~D[2030-05-01], ends_on: ~D[2030-05-31]}),
        current:
          GamesFixtures.season_fixture(%{starts_on: ~D[2030-06-01], ends_on: ~D[2030-06-30]}),
        upcoming:
          GamesFixtures.season_fixture(%{starts_on: ~D[2030-07-01], ends_on: ~D[2030-07-31]})
      }
    end

    test "lists current and upcoming seasons after a blank Select option", %{
      conn: conn,
      admin: admin,
      past: past,
      current: current,
      upcoming: upcoming
    } do
      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/new")

      assert has_element?(live, ~s(#{@season_select} option[value="#{current.id}"]))
      assert has_element?(live, ~s(#{@season_select} option[value="#{upcoming.id}"]))
      refute has_element?(live, ~s(#{@season_select} option[value="#{past.id}"]))
      assert has_element?(live, ~s(#{@season_select} option[value=""]), "Select")
    end

    test "a new riddle starts in the current season", %{
      conn: conn,
      admin: admin,
      current: current
    } do
      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/new")

      assert has_element?(live, ~s(#{@season_select} option[value="#{current.id}"][selected]))
    end

    test "a new riddle's season follows the Live date the editor types", %{
      conn: conn,
      admin: admin,
      upcoming: upcoming
    } do
      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/new")

      live
      |> form("#riddle-form", riddle: %{live_date: "2030-07-10T09:30"})
      |> render_change(%{"_target" => ["riddle", "live_date"]})

      assert has_element?(live, ~s(#{@season_select} option[value="#{upcoming.id}"][selected]))
    end

    test "saves a draft into an upcoming season", %{
      conn: conn,
      admin: admin,
      upcoming: upcoming
    } do
      category = GamesFixtures.category_fixture()
      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/new")

      live
      |> form("#riddle-form",
        riddle: %{
          name: "Ahead of time",
          description: "Ready early",
          answers: "early",
          category_id: category.id,
          season_id: upcoming.id
        }
      )
      |> render_submit()

      assert Riddlr.Repo.get_by!(Riddlr.Games.Riddle, name: "Ahead of time").season_id ==
               upcoming.id
    end

    test "a draft in a past season keeps it selected and can pick another", %{
      conn: conn,
      admin: admin,
      past: past,
      current: current
    } do
      # Filed in May while May was current; today it is past.
      Riddlr.Clock.Frozen.freeze(~U[2030-05-15 12:00:00Z])
      riddle = GamesFixtures.riddle_fixture(%{season_id: past.id})
      Riddlr.Clock.Frozen.freeze(~U[2030-06-15 12:00:00Z])

      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/#{riddle}/edit")

      assert has_element?(live, ~s(#{@season_select} option[value="#{past.id}"][selected]))

      live
      |> form("#riddle-form", riddle: %{season_id: current.id})
      |> render_submit()

      assert Riddlr.Repo.reload(riddle).season_id == current.id
    end

    test "a riddle that has gone live shows its season as text", %{
      conn: conn,
      admin: admin,
      current: current
    } do
      riddle =
        GamesFixtures.riddle_fixture(%{
          season_id: current.id,
          publish_status: "published",
          play_status: "completed",
          live_date: ~U[2030-06-10 16:00:00Z]
        })

      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/#{riddle}/edit")

      assert has_element?(live, "#riddle-season-locked", current.name)
      refute has_element?(live, @season_select)
    end

    test "saves a draft with no season", %{conn: conn, admin: admin, current: current} do
      riddle = GamesFixtures.riddle_fixture(%{season_id: current.id})

      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/#{riddle}/edit")

      live
      |> form("#riddle-form", riddle: %{season_id: ""})
      |> render_submit()

      assert Riddlr.Repo.reload(riddle).season_id == nil
    end

    test "says so when the Season follows the Live date", %{
      conn: conn,
      admin: admin,
      current: current,
      upcoming: upcoming
    } do
      riddle =
        GamesFixtures.riddle_fixture(%{
          season_id: current.id,
          live_date: ~U[2030-06-20 16:00:00Z]
        })

      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/#{riddle}/edit")

      live
      |> form("#riddle-form", riddle: %{live_date: "2030-07-10T09:30"})
      |> render_submit()

      assert has_element?(live, "#flash-info", "Moved to #{upcoming.name} to match Live date")
      assert Riddlr.Repo.reload(riddle).season_id == upcoming.id
    end

    test "still says so after a failed save", %{
      conn: conn,
      admin: admin,
      current: current,
      upcoming: upcoming
    } do
      riddle =
        GamesFixtures.riddle_fixture(%{
          season_id: current.id,
          live_date: ~U[2030-06-20 16:00:00Z]
        })

      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/#{riddle}/edit")

      live
      |> form("#riddle-form", riddle: %{name: "", live_date: "2030-07-10T09:30"})
      |> render_submit()

      live
      |> form("#riddle-form", riddle: %{name: "Fixed"})
      |> render_submit()

      assert has_element?(live, "#flash-info", "Moved to #{upcoming.name} to match Live date")
    end

    test "shows the Season and its dates when a published riddle's Live date is outside it", %{
      conn: conn,
      admin: admin,
      current: current
    } do
      riddle = GamesFixtures.riddle_fixture(%{season_id: current.id, publish_status: "published"})

      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/#{riddle}/edit")

      # August 10 is after every season.
      html =
        live
        |> form("#riddle-form", riddle: %{live_date: "2030-08-10T09:30"})
        |> render_submit()

      assert has_element?(live, "#riddle-form [name='riddle[live_date]'][aria-invalid]")
      assert html =~ current.name
      assert Riddlr.Repo.reload(riddle).play_status == "closed"
    end
  end

  describe "Season, with none current" do
    test "a new riddle starts in the soonest upcoming season", %{conn: conn, admin: admin} do
      Riddlr.Clock.Frozen.freeze(~U[2030-06-15 12:00:00Z])
      later = GamesFixtures.season_fixture(%{starts_on: ~D[2030-08-01], ends_on: ~D[2030-08-31]})
      sooner = GamesFixtures.season_fixture(%{starts_on: ~D[2030-07-01], ends_on: ~D[2030-07-31]})

      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/new")

      assert has_element?(live, ~s(#{@season_select} option[value="#{sooner.id}"][selected]))
      refute has_element?(live, ~s(#{@season_select} option[value="#{later.id}"][selected]))
    end
  end

  describe "Season, with no current or upcoming season" do
    test "a draft in a past season can drop it", %{conn: conn, admin: admin} do
      Riddlr.Clock.Frozen.freeze(~U[2030-05-15 12:00:00Z])
      past = GamesFixtures.season_fixture(%{starts_on: ~D[2030-05-01], ends_on: ~D[2030-05-31]})
      riddle = GamesFixtures.riddle_fixture(%{season_id: past.id})
      Riddlr.Clock.Frozen.freeze(~U[2030-06-15 12:00:00Z])

      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/#{riddle}/edit")

      live
      |> form("#riddle-form", riddle: %{season_id: ""})
      |> render_submit()

      assert Riddlr.Repo.reload(riddle).season_id == nil
    end

    test "sends the editor to create a season first", %{conn: conn, admin: admin} do
      {:ok, live, _html} = conn |> log_in_user(admin) |> live(~p"/admin/riddles/new")

      assert has_element?(live, ~s(#riddle-season-missing a[href="/admin/seasons"]))
      refute has_element?(live, @season_select)
    end
  end

  describe "Create riddle with auto-scheduling" do
    setup do
      category =
        Riddlr.Repo.get_by(Riddlr.Games.Category, name: "logic") ||
          Riddlr.Repo.insert!(%Riddlr.Games.Category{name: "logic"})

      # The form needs a current or upcoming season to put the riddle in.
      GamesFixtures.default_season_fixture()

      %{category: category}
    end

    test "auto-schedules when created with published status and future live_date", %{
      conn: conn,
      admin: admin,
      category: category
    } do
      future_live_date = @future

      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles")
      index_live |> element("a[href='/admin/riddles/new']") |> render_click()

      index_live
      |> form("#riddle-form",
        riddle: %{
          name: "Auto-schedule test",
          description: "Will this be scheduled?",
          answers: "keyboard\na keyboard",
          solve_time: 120,
          category_id: category.id,
          publish_status: "published",
          live_date: format_datetime_local(future_live_date)
        }
      )
      |> render_submit()

      riddle = Riddlr.Repo.get_by(Riddlr.Games.Riddle, name: "Auto-schedule test")
      assert riddle.play_status == "scheduled"
      assert riddle.publish_status == "published"

      jobs =
        Oban.Job
        |> where([j], j.queue == "game_lifecycle")
        |> where([j], fragment("?->>'riddle_id' = ?", j.args, ^to_string(riddle.id)))
        |> where([j], j.state in ["scheduled", "available"])
        |> Riddlr.Repo.all()

      assert length(jobs) == 2
    end

    test "the scheduled flash shows the lobby time in the Live date format", %{
      conn: conn,
      admin: admin,
      category: category
    } do
      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles")
      index_live |> element("a[href='/admin/riddles/new']") |> render_click()

      index_live
      |> form("#riddle-form",
        riddle: %{
          name: "Lobby time format",
          description: "When does the lobby open?",
          answers: "keyboard",
          solve_time: 120,
          category_id: category.id,
          publish_status: "published",
          live_date: format_datetime_local(@future)
        }
      )
      |> render_submit()

      riddle = Riddlr.Repo.get_by(Riddlr.Games.Riddle, name: "Lobby time format")
      ready_at = DateTime.add(riddle.live_date, -riddle.ready_before_seconds, :second)

      assert has_element?(
               index_live,
               "#flash-info",
               RiddlrWeb.AdminTime.live_time_display(ready_at)
             )
    end

    test "does not schedule when created with draft status", %{
      conn: conn,
      admin: admin,
      category: category
    } do
      future_live_date = @future

      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles")
      index_live |> element("a[href='/admin/riddles/new']") |> render_click()

      index_live
      |> form("#riddle-form",
        riddle: %{
          name: "Draft test riddle",
          description: "Stays closed",
          answers: "keyboard",
          solve_time: 120,
          category_id: category.id,
          publish_status: "draft",
          live_date: format_datetime_local(future_live_date)
        }
      )
      |> render_submit()

      riddle = Riddlr.Repo.get_by(Riddlr.Games.Riddle, name: "Draft test riddle")
      assert riddle.play_status == "closed"
    end
  end

  describe "Edit riddle" do
    test "refuses a save once the editor's role is taken away", %{conn: conn, admin: admin} do
      riddle = GamesFixtures.riddle_fixture()
      conn = log_in_user(conn, admin)
      {:ok, edit_live, _html} = live(conn, ~p"/admin/riddles/#{riddle.id}/edit")

      admin |> Ecto.Changeset.change(role: :viewer) |> Riddlr.Repo.update!()

      assert {:error, {:live_redirect, %{to: "/"}}} =
               edit_live
               |> form("#riddle-form", riddle: %{name: "Taken over"})
               |> render_submit()

      assert Riddlr.Games.get_riddle!(riddle.id).name == riddle.name
    end

    test "updates riddle with valid data", %{conn: conn, admin: admin} do
      riddle = GamesFixtures.riddle_fixture()
      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles?status=draft")

      index_live |> element("#riddles-#{riddle.id} a[href$='/edit']") |> render_click()

      assert_patch(index_live, ~p"/admin/riddles/#{riddle.id}/edit")
      assert has_element?(index_live, "#riddle-form")

      updated_attrs = %{
        name: "Updated Riddle Name",
        description: "Updated description"
      }

      assert index_live
             |> form("#riddle-form", riddle: updated_attrs)
             |> render_submit()

      assert_patch(index_live, ~p"/admin/riddles?status=draft")

      assert has_element?(index_live, "#flash-info")
      assert has_element?(index_live, "#riddles-#{riddle.id}", "Updated Riddle Name")
    end

    test "displays error on invalid data", %{conn: conn, admin: admin} do
      riddle = GamesFixtures.riddle_fixture()
      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles?status=draft")

      index_live |> element("#riddles-#{riddle.id} a[href$='/edit']") |> render_click()

      index_live
      |> form("#riddle-form", riddle: %{name: ""})
      |> render_submit()

      assert has_element?(index_live, "#riddle-form [name='riddle[name]'][aria-invalid]")
    end
  end

  describe "Scheduling from the form" do
    test "moving the live date reschedules the jobs", %{conn: conn, admin: admin} do
      riddle = GamesFixtures.scheduled_riddle_fixture()
      old_job_ids = riddle.id |> pending_jobs() |> Enum.map(& &1.id) |> Enum.sort()

      new_live_date = DateTime.add(@future, 2, :day)
      conn = log_in_user(conn, admin)
      {:ok, view, _html} = live(conn, ~p"/admin/riddles/#{riddle}/edit")

      view
      |> form("#riddle-form", riddle: %{live_date: format_datetime_local(new_live_date)})
      |> render_submit()

      jobs = pending_jobs(riddle.id)
      assert length(jobs) == 2
      refute Enum.any?(jobs, &(&1.id in old_job_ids))

      live_job = Enum.find(jobs, &(&1.worker == "Riddlr.Workers.LiveRiddleTransitionWorker"))

      assert DateTime.truncate(live_job.scheduled_at, :second) ==
               DateTime.truncate(new_live_date, :second)
    end

    test "rolling a scheduled riddle back to draft cancels its jobs", %{conn: conn, admin: admin} do
      riddle = GamesFixtures.scheduled_riddle_fixture()
      conn = log_in_user(conn, admin)
      {:ok, view, _html} = live(conn, ~p"/admin/riddles/#{riddle}/edit")

      view
      |> form("#riddle-form", riddle: %{publish_status: "draft"})
      |> render_submit()

      assert pending_jobs(riddle.id) == []
      assert Riddlr.Games.get_riddle!(riddle.id).play_status == "closed"
    end

    test "a live date in the past saves the riddle without scheduling or crashing", %{
      conn: conn,
      admin: admin
    } do
      riddle = GamesFixtures.riddle_fixture(%{publish_status: "published"})
      past = ~U[2020-06-15 16:00:00Z]

      conn = log_in_user(conn, admin)
      {:ok, index_live, _html} = live(conn, ~p"/admin/riddles")
      index_live |> element("#riddles-#{riddle.id} a[href$='/edit']") |> render_click()

      index_live
      |> form("#riddle-form", riddle: %{live_date: format_datetime_local(past)})
      |> render_submit()

      assert has_element?(index_live, "#flash-info")
      assert Riddlr.Games.get_riddle!(riddle.id).play_status == "closed"
      assert pending_jobs(riddle.id) == []
    end
  end

  describe "edit form play_status display" do
    test "shows current play status as read-only badge", %{conn: conn, admin: admin} do
      riddle = GamesFixtures.riddle_fixture(%{play_status: "scheduled"})
      conn = log_in_user(conn, admin)

      {:ok, view, html} = live(conn, ~p"/admin/riddles/#{riddle}/edit")

      assert has_element?(view, ".adm-badge.adm-badge--scheduled", "scheduled")
      # Should NOT have a select input for play_status
      refute html =~ ~r/<select[^>]*name="riddle\[play_status\]"/
    end

    test "shows post game chat field when riddle is completed", %{conn: conn, admin: admin} do
      riddle =
        GamesFixtures.riddle_fixture(%{play_status: "completed", archive_after_seconds: 5})

      conn = log_in_user(conn, admin)

      {:ok, view, _html} = live(conn, ~p"/admin/riddles/#{riddle}/edit")

      assert has_element?(
               view,
               "#riddle-form input[name='riddle[archive_after_seconds]'][value='5']"
             )
    end

    test "shows post game chat field when riddle is archived", %{conn: conn, admin: admin} do
      riddle =
        GamesFixtures.riddle_fixture(%{play_status: "archived", archive_after_seconds: 10})

      conn = log_in_user(conn, admin)

      {:ok, view, _html} = live(conn, ~p"/admin/riddles/#{riddle}/edit")

      assert has_element?(
               view,
               "#riddle-form input[name='riddle[archive_after_seconds]'][value='10']"
             )
    end

    test "post game chat field is always visible", %{
      conn: conn,
      admin: admin
    } do
      riddle = GamesFixtures.riddle_fixture(%{play_status: "live"})
      conn = log_in_user(conn, admin)

      {:ok, view, _html} = live(conn, ~p"/admin/riddles/#{riddle}/edit")

      assert has_element?(view, "#riddle-form input[name='riddle[archive_after_seconds]']")
    end
  end

  # Helper to format datetime for datetime-local input.
  # Converts UTC to Eastern time first, mimicking what a browser sends
  # when the admin's timezone is America/New_York.
  # Play status jobs only; Notification jobs live on their own queue.
  defp pending_jobs(riddle_id) do
    Oban.Job
    |> where([j], j.queue == "game_lifecycle")
    |> where([j], fragment("?->>'riddle_id' = ?", j.args, ^to_string(riddle_id)))
    |> where([j], j.state in ["available", "scheduled", "retryable"])
    |> Riddlr.Repo.all()
  end

  defp format_datetime_local(datetime) do
    {:ok, eastern} = DateTime.shift_zone(datetime, "America/New_York")
    Calendar.strftime(eastern, "%Y-%m-%dT%H:%M:%S")
  end
end
