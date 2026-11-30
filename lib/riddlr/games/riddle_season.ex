defmodule Riddlr.Games.RiddleSeason do
  @moduledoc """
  Keeps a riddle's Season in step with its Live date when the riddle is
  saved, and refuses saves that break the Season rules.
  `Riddlr.Games.Schedule.save/2` runs `resolve/2` on the riddle changeset
  before it decides what the save does.

  A save picks the riddle's Season in this order:

    1. If the save changes the Season, keep it.
    2. Otherwise, if the save changes the Live date and the new Live date
       falls in a current or upcoming Season, use that Season. It may
       already be the riddle's Season.
    3. Otherwise, keep the Season the riddle has.

  A riddle that has gone live (live, completed or archived) keeps its
  Season: step 2 never moves it, and the save can't change it.

  Then it checks the result:

    * A Season the save sets must be current or upcoming. A riddle that has
      not gone live may leave a past Season, and may have no Season.
    * A riddle that will be published after the save must have a Season, and
      its Live date must fall inside it. The Live date check runs only on a
      save that publishes the riddle, or changes its Live date or Season.
  """

  import Ecto.Changeset
  import Ecto.Query, warn: false

  alias Riddlr.Games.Riddle
  alias Riddlr.Games.Season
  alias Riddlr.Repo

  @doc """
  Picks the riddle's Season for the save at `now` and checks it. The checks
  run on an invalid changeset too, so the editor sees every error at once.
  """
  @spec resolve(Ecto.Changeset.t(), DateTime.t()) :: Ecto.Changeset.t()
  def resolve(%Ecto.Changeset{} = changeset, now) do
    changeset
    |> validate_picked_season(now)
    |> follow_live_date(now)
    |> validate_live_date_in_season()
    |> validate_published_has_season()
  end

  # A draft may have no Season; a riddle that will be published must have one.
  @spec validate_published_has_season(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  defp validate_published_has_season(changeset) do
    if get_field(changeset, :publish_status) == "published",
      do: validate_required(changeset, :season_id),
      else: changeset
  end

  # A Season the save sets outright must be current or upcoming, and a riddle
  # that has gone live keeps its Season.
  @spec validate_picked_season(Ecto.Changeset.t(), DateTime.t()) :: Ecto.Changeset.t()
  defp validate_picked_season(changeset, now) do
    case fetch_change(changeset, :season_id) do
      {:ok, season_id} ->
        cond do
          played?(changeset) ->
            add_error(changeset, :season_id, "can't change: the riddle has gone live")

          past_season(season_id, now) ->
            add_error(changeset, :season_id, "is a past season; pick a current or upcoming one")

          true ->
            changeset
        end

      :error ->
        changeset
    end
  end

  # A saved riddle that had gone live, or that this save sends live. A new
  # riddle has no Season to keep.
  @spec played?(Ecto.Changeset.t()) :: boolean()
  defp played?(%Ecto.Changeset{data: %Riddle{id: nil}}), do: false

  defp played?(changeset),
    do: Enum.any?([changeset.data, apply_changes(changeset)], &Riddle.played?/1)

  # The Season with `season_id`, if it is past at `now`.
  @spec past_season(integer() | nil, DateTime.t()) :: Season.t() | nil
  defp past_season(season_id, now) do
    case get_season(season_id) do
      %Season{} = season -> if Season.status(season, now) == :past, do: season
      nil -> nil
    end
  end

  # A draft may have no Season.
  @spec get_season(integer() | nil) :: Season.t() | nil
  defp get_season(nil), do: nil
  defp get_season(season_id), do: Repo.get(Season, season_id)

  # A riddle that has gone live doesn't follow its Live date.
  @spec follow_live_date(Ecto.Changeset.t(), DateTime.t()) :: Ecto.Changeset.t()
  defp follow_live_date(changeset, now) do
    with false <- changed?(changeset, :season_id),
         false <- played?(changeset),
         %DateTime{} = live_date <- get_change(changeset, :live_date),
         %Season{id: season_id} <- open_season_holding(live_date, now) do
      put_change(changeset, :season_id, season_id)
    else
      _ -> changeset
    end
  end

  # A riddle that will be published after the save must go live inside its
  # Season. Only a save that publishes the riddle, or moves its Live date or
  # Season, is checked, so other edits to a published riddle still save.
  @spec validate_live_date_in_season(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  defp validate_live_date_in_season(changeset) do
    live_date = get_field(changeset, :live_date)

    with true <- get_field(changeset, :publish_status) == "published",
         %DateTime{} <- live_date,
         true <- Enum.any?([:publish_status, :live_date, :season_id], &changed?(changeset, &1)),
         %Season{} = season <- get_season(get_field(changeset, :season_id)),
         false <- Season.holds?(season, live_date) do
      season = Season.with_days(season)

      add_error(changeset, :live_date, "must fall within %{season} (%{starts_on} to %{ends_on})",
        season: season.name,
        starts_on: Date.to_iso8601(season.starts_on),
        ends_on: Date.to_iso8601(season.ends_on)
      )
    else
      _ -> changeset
    end
  end

  # The current or upcoming Season that holds `instant`, if any.
  @spec open_season_holding(DateTime.t(), DateTime.t()) :: Season.t() | nil
  defp open_season_holding(instant, now) do
    Season
    |> where([s], s.starts_at <= ^instant and s.ends_at > ^instant)
    |> where([s], s.ends_at > ^now)
    |> Repo.one()
  end
end
