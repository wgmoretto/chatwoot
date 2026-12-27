class V2::Reports::SupportInsightsBuilder
  LIMIT = 100
  TOPICS = {
    launcher: /\b(launcher|patcher|patch|instalacao|instalar|download|client crash|main\.exe|nao abre)\b/,
    connection: /\b(disconnect(?:ed)?|desconect(?:ado|ou)|lag|latencia|ping alto|levando dc|tomei dc|servidor offline)\b/,
    items: /\b(itens?|items?|bau|warehouse|inventario|inventory|trade|chaos machine|jewel|zen)\b/,
    progression: /\b(resets?|master reset|master level|level up|upar|exp|xp|experiencia|pontos de atributo)\b/,
    events: /\b(blood castle|devil square|chaos castle|castle siege|illusion temple|eventos?|events?)\b/,
    credits: /\b(doacao|doacoes|donate|donation|wcoins?|wcoin[cp]|goblin points|cash shop|creditos|vip)\b/,
    access: /\b(login|senha|password|acesso|entrar|sign in|log in|bloquead[oa]|locked)\b/,
    billing: /\b(pix|boleto|pagamentos?|cobrancas?|faturas?|cartao|payment|charged?|billing|invoice)\b/,
    refunds: /\b(estorno|reembolso|cancelar|cancelamento|refund|cancel|cancellation)\b/,
    delivery: /\b(entrega|rastreio|rastreamento|atraso|frete|nao chegou|delivery|shipping|tracking)\b/,
    technical: /\b(erro|bug|falha|travou|trava|nao funciona|error|crash|broken|not working)\b/
  }.freeze
  NEXT_STEP = /\b(acesse|clique|envie|tente|verifique|confirme|retorno|prazo|ate (amanha|hoje|\d+)|em \d+|click|send|try|check|confirm|within)\b/

  def initialize(account, days)
    @account = account
    @period = days.days.ago..Time.current
  end

  def build
    ratings = @account.csat_survey_responses.joins(:conversation)
                      .where(csat_survey_responses: { created_at: @period })
                      .group('conversations.inbox_id', :rating).count
    @account.inboxes.order(:name).map do |inbox|
      messages = public_messages.where(inbox_id: inbox.id)
      ids = recent_ids(messages, LIMIT + 1)
      counts = (1..5).map { |rating| ratings.fetch([inbox.id, rating], 0) }
      summarize(rows_for(messages, ids.first(LIMIT))).merge(
        id: inbox.id, name: inbox.name, limited: ids.size > LIMIT,
        csat_total: counts.sum, csat_positive: counts.last(2).sum
      )
    end
  end

  def sample(inbox)
    messages = public_messages
    messages = messages.where(inbox_id: inbox.id) if inbox
    ids = recent_ids(messages, 20)
    names = @account.inboxes.pluck(:id, :name).to_h
    rows_for(messages, ids).group_by(&:first).filter_map do |_, rows|
      dialogue = rows.drop_while { |row| row[2] != 'incoming' || row[3].blank? }
      next if dialogue.empty?

      dialogue.select! { |row| row[3].present? && (row[2] == 'incoming' || human_reply?(row)) }
      dialogue = dialogue.first(4) + dialogue.last(4) if dialogue.size > 8
      excerpts = dialogue.map { |row| { role: row[2] == 'incoming' ? 'customer' : 'agent', text: row[3].first(400) } }
      { inbox: names[rows.first.last], messages: excerpts }
    end
  end

  private

  def public_messages
    @account.messages.where(created_at: @period, private: false)
            .where.not(status: :failed).where("content_attributes->>'deleted' IS DISTINCT FROM 'true'")
  end

  def recent_ids(messages, limit)
    messages.incoming.reorder(nil).group(:conversation_id)
            .order(Arel.sql('MAX(created_at) DESC, conversation_id DESC')).limit(limit).pluck(:conversation_id)
  end

  def rows_for(messages, ids)
    messages.where(conversation_id: ids, message_type: %i[incoming outgoing])
            .reorder(:created_at, :id)
            .pluck(:conversation_id, :created_at, :message_type, Arel.sql('LEFT(COALESCE(processed_message_content, content), 4000)'),
                   :sender_type, Arel.sql("content_attributes->>'external_echo'"),
                   Arel.sql("content_attributes->>'automation_rule_id'"), Arel.sql("additional_attributes->>'campaign_id'"), :inbox_id)
  end

  def summarize(rows)
    total = 0
    topics = Hash.new(0)
    waits = []
    customer_last = 0
    guided = 0
    rows.group_by(&:first).each_value do |messages|
      messages = messages.drop_while { |row| row[2] != 'incoming' }
      next if messages.empty?

      total += 1
      dialogue = messages.select { |row| row[2] == 'incoming' || human_reply?(row) }
      incoming, replies = dialogue.partition { |row| row[2] == 'incoming' }
      classify(incoming).each { |topic| topics[topic] += 1 }
      next if replies.empty?

      waits << (replies.first[1] - incoming.first[1]).to_i
      customer_last += 1 if dialogue.last[2] == 'incoming'
      guided += 1 if replies.any? { |row| NEXT_STEP.match?(normalize(row[3])) }
    end
    { total: total, answered: waits.size, wait_seconds: waits.sum, customer_last: customer_last, guided: guided, topics: topics }
  end

  def human_reply?(row)
    _, _, type, _, sender, echo, automation, campaign = row
    type == 'outgoing' && (sender == 'User' || echo == 'true') && automation.blank? && campaign.blank?
  end

  def classify(messages)
    texts = messages.map { |row| normalize(row[3]) }
    matches = TOPICS.filter_map { |topic, pattern| topic if texts.any? { |text| pattern.match?(text) } }
    matches.empty? ? [:other] : matches
  end

  def normalize(text)
    I18n.transliterate(text.to_s.downcase)
  end
end
