defmodule Riddlr.Repo.Migrations.AllowRiddlesWithoutSeason do
  use Ecto.Migration

  # A draft may have no season, so an editor can file it under a later one.
  # A riddle needs a season to publish; Riddlr.Games.RiddleSeason checks that.
  def up do
    execute "ALTER TABLE riddles ALTER COLUMN season_id DROP NOT NULL"
  end

  # Fails if any riddle has no season.
  def down do
    execute "ALTER TABLE riddles ALTER COLUMN season_id SET NOT NULL"
  end
end
