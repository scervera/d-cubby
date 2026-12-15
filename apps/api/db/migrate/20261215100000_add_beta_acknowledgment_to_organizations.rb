# Public beta: when, and by whom, the organization acknowledged that D-cubby is a beta and
# that it keeps independent copies of its files. First-run setup records it; workspaces set
# up before the notice existed have none until an admin acknowledges it (they're never
# locked out for lacking it).
class AddBetaAcknowledgmentToOrganizations < ActiveRecord::Migration[8.1]
  def change
    add_column :organizations, :beta_acknowledged_at, :datetime
    add_reference :organizations, :beta_acknowledged_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
  end
end
