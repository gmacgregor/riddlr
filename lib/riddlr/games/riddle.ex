defmodule Riddlr.Games.Riddle do
  @moduledoc """
  Riddle schema representing a puzzle in the system.

  ## Play Status Lifecycle

  Riddles transition through six play statuses in order:

      closed → scheduled → ready → live → completed → archived

  ### State Descriptions

  - **closed**: Initial state, not scheduled for play
  - **scheduled**: Published with live_date set, workers scheduled
  - **ready**: `ready_before_seconds` before live_date, ready to go live
  - **live**: Currently accepting answers from players
  - **completed**: Solve time expired, cooldown period starts
  - **archived**: Cooldown complete, riddle moved to archive

  ### Automatic Transitions

  State transitions are triggered by:

  1. **Manual scheduling**: Admin sets live_date + publish_status
  2. **Oban workers**: Time-based transitions (ready, live, complete)
  3. **Cooldown timer**: Auto-archive after configurable delay

  A round always runs its full `solve_time`. The first correct answer records the
  First solver on the row and nothing more — it does not end the round.

  ### Scheduling Behavior

  - **Rescheduling**: Changing live_date cancels old jobs and schedules new ones
  - **Draft rollback**: Moving to draft status cancels all pending workers
  - **Archive cooldown**: Configurable via `archive_after_seconds` (default: 180)
    - Set to 0 to skip cooldown and archive immediately

  All of the above happen inside `Games.save_riddle/3`, which owns the schedule.

  ### Example Flow

      # Publishing with a future live date schedules the riddle
      {:ok, riddle} = Games.save_riddle(scope, riddle, %{
        publish_status: "published",
        live_date: ~U[2026-04-01 14:00:00Z]
      })
      # => play_status: "scheduled", 2 jobs scheduled

      # System automatically transitions:
      # - 13:50:00 => play_status: "ready"
      # - 14:00:00 => play_status: "live"
      # - [+solve_time] => play_status: "completed"
      # - [+archive_after_seconds] => play_status: "archived"

  ## Fields

  See schema definition for complete field list.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}
  @play_statuses ~w(closed scheduled ready live completed archived)
  @publish_statuses ~w(draft published)
  @difficulties ~w(easy medium hard expert)

  @solve_time 120
  @hint_delay 60

  @ready_before_seconds 600

  # `scheduled` may skip to `live`: when both jobs fall due at once (the app
  # was down at drop time), the Live job can run before the Ready job.
  @valid_transitions %{
    "closed" => ["scheduled"],
    "scheduled" => ["ready", "live", "closed"],
    "ready" => ["live", "closed"],
    "live" => ["completed"],
    "completed" => ["archived"],
    "archived" => []
  }

  schema "riddles" do
    field :name, :string
    field :description, :string
    field :answers, {:array, :string}, default: []
    field :play_status, :string, default: "closed"
    field :solve_time, :integer, default: @solve_time
    field :difficulty, :string, default: "easy"
    field :hint, :string
    field :hint_delay, :integer, default: @hint_delay
    field :live_date, :utc_datetime
    field :publish_status, :string, default: "draft"
    # Milliseconds from `live_date` to the first correct answer.
    field :first_solve_time, :integer
    field :completion_rate, :float
    field :average_solve_time, :float
    field :archive_after_seconds, :integer, default: 180
    field :ready_before_seconds, :integer, default: @ready_before_seconds

    # Set by the database (`riddles_number_seq`) when the riddle is inserted,
    # never cast from attrs. Rows from before the sequence may be nil.
    field :number, :integer, read_after_writes: true

    belongs_to :category, Riddlr.Games.Category
    belongs_to :season, Riddlr.Games.Season
    belongs_to :first_solver, Riddlr.Accounts.User

    timestamps(type: :utc_datetime)
  end

  @doc """
  Whether the riddle has gone live: its play status is live, completed or
  archived. A riddle that has gone live keeps its Season.
  """
  @spec played?(t()) :: boolean()
  def played?(%__MODULE__{play_status: status}), do: status in ~w(live completed archived)

  @doc false
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(riddle, attrs) do
    riddle
    |> cast(attrs, [
      :name,
      :description,
      :play_status,
      :solve_time,
      :category_id,
      :season_id,
      :difficulty,
      :hint,
      :hint_delay,
      :live_date,
      :publish_status,
      :first_solver_id,
      :first_solve_time,
      :completion_rate,
      :average_solve_time,
      :archive_after_seconds,
      :ready_before_seconds
    ])
    |> cast_answers(attrs)
    |> validate_required([:name, :description, :answers, :solve_time, :category_id])
    |> validate_answers()
    |> foreign_key_constraint(:category_id)
    |> foreign_key_constraint(:season_id)
    |> validate_inclusion(:play_status, @play_statuses)
    |> validate_play_status_transition()
    |> validate_inclusion(:publish_status, @publish_statuses)
    |> validate_inclusion(:difficulty, @difficulties, allow_nil: true)
    |> validate_number(:solve_time, greater_than: 0)
    |> validate_number(:hint_delay, greater_than_or_equal_to: 0)
    |> validate_number(:completion_rate,
      greater_than_or_equal_to: 0.0,
      less_than_or_equal_to: 100.0
    )
    |> validate_number(:average_solve_time, greater_than_or_equal_to: 0.0)
    |> validate_number(:archive_after_seconds, greater_than_or_equal_to: 0)
    |> validate_number(:ready_before_seconds, greater_than: 0)
    |> foreign_key_constraint(:first_solver_id)
    |> unique_constraint(:number)
  end

  @spec cast_answers(Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  defp cast_answers(changeset, attrs) do
    # Custom cast for answers to preserve empty strings for validation
    case Map.get(attrs, :answers) || Map.get(attrs, "answers") do
      nil ->
        changeset

      answers when is_list(answers) ->
        put_change(changeset, :answers, answers)

      _ ->
        changeset
    end
  end

  @spec validate_answers(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  defp validate_answers(changeset) do
    # Get the answers value from changes or data to handle explicit empty arrays
    answers = get_field(changeset, :answers)

    changeset
    |> validate_change(:answers, fn :answers, _answers ->
      if length(answers) > 0 do
        []
      else
        [answers: "must have at least one answer"]
      end
    end)
    |> maybe_add_empty_answers_error(answers)
    |> validate_change(:answers, fn :answers, answers ->
      if Enum.all?(answers, &(is_binary(&1) && String.trim(&1) != "")) do
        []
      else
        [answers: "all answers must be non-empty strings"]
      end
    end)
  end

  @spec maybe_add_empty_answers_error(Ecto.Changeset.t(), term()) :: Ecto.Changeset.t()
  defp maybe_add_empty_answers_error(changeset, answers) when is_list(answers) do
    if length(answers) == 0 do
      add_error(changeset, :answers, "must have at least one answer")
    else
      changeset
    end
  end

  defp maybe_add_empty_answers_error(changeset, _), do: changeset

  @spec validate_play_status_transition(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  defp validate_play_status_transition(changeset) do
    case {changeset.data.id, get_change(changeset, :play_status)} do
      # New record, skip validation
      {nil, _} -> changeset
      # No status change
      {_, nil} -> changeset
      {_, new_status} -> validate_transition(changeset, changeset.data.play_status, new_status)
    end
  end

  @spec validate_transition(Ecto.Changeset.t(), String.t() | nil, String.t()) ::
          Ecto.Changeset.t()
  defp validate_transition(changeset, current, new) when current == new, do: changeset
  defp validate_transition(changeset, nil, _new), do: changeset

  defp validate_transition(changeset, current, new) do
    if can_transition?(current, new) do
      changeset
    else
      add_error(changeset, :play_status, "cannot transition from #{current} to #{new}")
    end
  end

  @doc """
  The play status transition table: `%{from_status => [allowed_to_status]}`.

  Single source of truth for the Play state machine — used both by the
  changeset validation here and by `Riddlr.Games.transition/3`.
  """
  @spec valid_transitions() :: %{String.t() => [String.t()]}
  def valid_transitions, do: @valid_transitions

  @doc """
  Whether `from` may transition to `to`. Both accept strings or atoms.
  """
  @spec can_transition?(String.t() | atom(), String.t() | atom()) :: boolean()
  def can_transition?(from, to) do
    to_string(to) in Map.get(@valid_transitions, to_string(from), [])
  end

  @doc "The play status values a riddle may take."
  @spec play_statuses() :: [String.t()]
  def play_statuses, do: @play_statuses

  @doc "The publish status values a riddle may take."
  @spec publish_statuses() :: [String.t()]
  def publish_statuses, do: @publish_statuses

  @doc "The difficulty values a riddle may take."
  @spec difficulties() :: [String.t()]
  def difficulties, do: @difficulties

  @doc "The solve time, in seconds, a new riddle starts with."
  @spec default_solve_time() :: pos_integer()
  def default_solve_time, do: @solve_time

  @doc "The hint delay, in seconds, a new riddle starts with."
  @spec default_hint_delay() :: non_neg_integer()
  def default_hint_delay, do: @hint_delay

  @doc "How many seconds before its live date a new riddle turns ready."
  @spec default_ready_before_seconds() :: pos_integer()
  def default_ready_before_seconds, do: @ready_before_seconds
end
