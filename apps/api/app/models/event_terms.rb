# One version of what guests of an event agree to. Never changed once saved.
class EventTerms < ApplicationRecord
  self.table_name = "event_terms"

  belongs_to :event

  def readonly? = persisted?
end
