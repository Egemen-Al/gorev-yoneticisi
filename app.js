const supabaseClient = supabase.createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY);

const TABLES = {
  tasks: "tasks",
  categories: "kategoriler",
  comments: "yorumlar",
  mails: "kullanici_mailleri",
};

const VIEWS = {
  taskDetails: "v_gorev_detay",
  categoryReport: "v_kategori_raporu",
};

const MIN_PASSWORD_LENGTH = 6;

const PRIORITY_LABELS = {
  dusuk: "Düşük",
  orta: "Orta",
  yuksek: "Yüksek",
};

const STATUS_LABELS = {
  tamamlandi: "Tamamlandı",
  tarihsiz: "",
  gecikti: "Gecikti",
  bugun: "Bugün",
  bu_hafta: "Bu hafta",
  ileride: "",
};

const FILTERS = {
  hepsi: () => true,
  aktif: (task) => !task.is_done,
  tamamlanan: (task) => task.is_done,
};

const EMPTY_MESSAGES = {
  hepsi: "Henüz görev yok. İlk görevini yukarıdan ekleyebilirsin.",
  aktif: "Yapılacak görev kalmadı.",
  tamamlanan: "Tamamlanan görev yok. Bir görevi bitirdiğinde burada görünür.",
};

const AUTH_MODES = {
  login: {
    title: "Giriş yap",
    submit: "Giriş yap",
    switchText: "Hesabın yok mu?",
    switchAction: "Hesap oluştur",
    passwordAutocomplete: "current-password",
  },
  signup: {
    title: "Hesap oluştur",
    submit: "Hesap oluştur",
    switchText: "Zaten hesabın var mı?",
    switchAction: "Giriş yap",
    passwordAutocomplete: "new-password",
  },
};

const $ = (id) => document.getElementById(id);

const elements = {
  authSection: $("auth-section"),
  authForm: $("auth-form"),
  authFormTitle: $("auth-form-title"),
  authMessage: $("auth-message"),
  authSubmit: $("auth-submit"),
  authToggle: $("auth-toggle"),
  authSwitchText: $("auth-switch-text"),
  emailInput: $("email"),
  passwordInput: $("password"),
  passwordHint: $("password-hint"),
  appSection: $("app-section"),
  todayWeekday: $("today-weekday"),
  todayDate: $("today-date"),
  userEmail: $("user-email"),
  logoutButton: $("logout-btn"),
  viewTabs: document.querySelectorAll(".view-tab"),
  taskSidebar: $("task-sidebar"),
  tasksView: $("tasks-view"),
  reportView: $("report-view"),
  taskForm: $("task-form"),
  taskTitleInput: $("task-title"),
  taskCategorySelect: $("task-category"),
  taskDueInput: $("task-due"),
  taskList: $("task-list"),
  taskCount: $("task-count"),
  emptyState: $("empty-state"),
  activeCategory: $("active-category"),
  filterButtons: document.querySelectorAll(".filter"),
  filterCounts: document.querySelectorAll(".filter-count"),
  categoryList: $("category-list"),
  categoryForm: $("category-form"),
  categoryName: $("category-name"),
  categoryColor: $("category-color"),
  reportCards: $("report-cards"),
  reportTableBody: $("report-table-body"),
  reportUpcoming: $("report-upcoming"),
};

const state = {
  tasks: [],
  categories: [],
  activeFilter: "hepsi",
  activeCategoryId: null,
  openTaskId: null,
  activeView: "gorevler",
  authMode: "login",
};

// ---------- Yardımcılar ----------

function createElement(tag, className, text) {
  const element = document.createElement(tag);
  if (className) element.className = className;
  if (text !== undefined) element.textContent = text;
  return element;
}

function formatDate(isoDate) {
  if (!isoDate) return "";
  return new Date(`${isoDate}T00:00:00`).toLocaleDateString("tr-TR", { day: "numeric", month: "short" });
}

function showError(action, error) {
  alert(`${action}: ${error.message}`);
}

// ---------- Giriş / kayıt ----------

function showAuthMessage(text, type = "error") {
  elements.authMessage.textContent = text;
  elements.authMessage.className = `auth-message ${type}`;
}

function clearAuthMessage() {
  showAuthMessage("");
}

function getCredentials() {
  return {
    email: elements.emailInput.value.trim(),
    password: elements.passwordInput.value,
  };
}

function setAuthMode(mode) {
  const copy = AUTH_MODES[mode];
  state.authMode = mode;
  elements.authFormTitle.textContent = copy.title;
  elements.authSubmit.textContent = copy.submit;
  elements.authSwitchText.textContent = copy.switchText;
  elements.authToggle.textContent = copy.switchAction;
  elements.passwordInput.autocomplete = copy.passwordAutocomplete;
  elements.passwordHint.classList.toggle("hidden", mode !== "signup");
  clearAuthMessage();
}

function toggleAuthMode() {
  setAuthMode(state.authMode === "login" ? "signup" : "login");
}

function validateCredentials({ email, password }) {
  if (!email) return "E-posta adresini yaz.";
  if (password.length < MIN_PASSWORD_LENGTH) return `Şifre en az ${MIN_PASSWORD_LENGTH} karakter olmalı.`;
  return null;
}

async function handleLogin(credentials) {
  const { error } = await supabaseClient.auth.signInWithPassword(credentials);
  if (error) showAuthMessage("E-posta ya da şifre hatalı. Tekrar dene.");
}

async function handleSignup(credentials) {
  const { data, error } = await supabaseClient.auth.signUp(credentials);

  if (error) {
    showAuthMessage(`Hesap oluşturulamadı: ${error.message}`);
    return;
  }

  if (!data.session) {
    setAuthMode("login");
    showAuthMessage("Hesap oluşturuldu. E-postana gelen bağlantıyla onayla, sonra giriş yap.", "success");
  }
}

async function handleAuthSubmit(event) {
  event.preventDefault();

  const credentials = getCredentials();
  const validationError = validateCredentials(credentials);
  if (validationError) {
    showAuthMessage(validationError);
    return;
  }

  elements.authSubmit.disabled = true;
  clearAuthMessage();

  if (state.authMode === "signup") {
    await handleSignup(credentials);
  } else {
    await handleLogin(credentials);
  }

  elements.authSubmit.disabled = false;
}

function handleLogout() {
  supabaseClient.auth.signOut();
}

// ---------- Ekranlar ----------

function renderToday() {
  const now = new Date();
  elements.todayWeekday.textContent = now.toLocaleDateString("tr-TR", { weekday: "long" });
  elements.todayDate.textContent = now.toLocaleDateString("tr-TR", { day: "numeric", month: "long" });
}

function showAuthScreen() {
  elements.appSection.classList.add("hidden");
  elements.authSection.classList.remove("hidden");
  state.tasks = [];
  state.categories = [];
  elements.taskList.replaceChildren();
}

let currentUserId = null;

function showAppScreen(user) {
  elements.authSection.classList.add("hidden");
  elements.appSection.classList.remove("hidden");
  elements.userEmail.textContent = user.email;
  renderToday();

  if (currentUserId === user.id) return;
  currentUserId = user.id;
  loadUserEmail(user);
  loadAll();
}

function renderSession(session) {
  if (session) {
    showAppScreen(session.user);
  } else {
    currentUserId = null;
    showAuthScreen();
  }
}

function setActiveView(view) {
  state.activeView = view;
  elements.viewTabs.forEach((tab) => {
    const isActive = tab.dataset.view === view;
    tab.classList.toggle("active", isActive);
    tab.setAttribute("aria-pressed", String(isActive));
  });
  const isReport = view === "rapor";
  elements.tasksView.classList.toggle("hidden", isReport);
  elements.taskSidebar.classList.toggle("hidden", isReport);
  elements.reportView.classList.toggle("hidden", !isReport);
  if (isReport) loadReport();
}

// ---------- Veri yükleme ----------

async function loadUserEmail(user) {
  const { data, error } = await supabaseClient
    .from(TABLES.mails)
    .select("email")
    .eq("user_id", user.id)
    .maybeSingle();

  if (!error && data) {
    elements.userEmail.textContent = data.email;
  }
}

async function loadAll() {
  await Promise.all([loadCategories(), loadTasks()]);
}

async function loadCategories() {
  const { data, error } = await supabaseClient
    .from(TABLES.categories)
    .select("id, ad, renk")
    .order("ad");

  if (error) {
    showError("Kategoriler yüklenemedi", error);
    return;
  }

  state.categories = data;
  if (state.activeCategoryId && !data.some((category) => category.id === state.activeCategoryId)) {
    state.activeCategoryId = null;
  }
  renderCategoryOptions(elements.taskCategorySelect, elements.taskCategorySelect.value);
  renderCategories();
  renderTasks();
}

async function loadTasks() {
  const { data, error } = await supabaseClient
    .from(VIEWS.taskDetails)
    .select("*")
    .order("is_done")
    .order("son_tarih", { ascending: true, nullsFirst: false })
    .order("created_at", { ascending: false });

  if (error) {
    showError("Görevler yüklenemedi", error);
    return;
  }

  state.tasks = data;
  renderCategories();
  renderTasks();
}

// ---------- Kategoriler ----------

function renderCategoryOptions(select, selectedId) {
  const empty = createElement("option", null, "Kategori yok");
  empty.value = "";
  const options = state.categories.map((category) => {
    const option = createElement("option", null, category.ad);
    option.value = category.id;
    return option;
  });
  select.replaceChildren(empty, ...options);
  select.value = selectedId ?? "";
}

function renderCategories() {
  const items = state.categories.map((category) => {
    const item = createElement("li", "category-item");

    const button = createElement("button", "category-button");
    button.type = "button";
    button.classList.toggle("active", state.activeCategoryId === category.id);
    button.setAttribute("aria-pressed", String(state.activeCategoryId === category.id));

    const dot = createElement("i", "dot");
    dot.style.background = category.renk;
    dot.setAttribute("aria-hidden", "true");

    const count = state.tasks.filter((task) => task.kategori_id === category.id && !task.is_done).length;
    button.append(dot, createElement("span", "category-name", category.ad), createElement("span", "filter-count", count));
    button.addEventListener("click", () => toggleCategoryFilter(category.id));

    const remove = createElement("button", "category-delete", "Sil");
    remove.type = "button";
    remove.setAttribute("aria-label", `${category.ad} kategorisini sil`);
    remove.addEventListener("click", () => deleteCategory(category));

    item.append(button, remove);
    return item;
  });
  elements.categoryList.replaceChildren(...items);
}

function toggleCategoryFilter(categoryId) {
  state.activeCategoryId = state.activeCategoryId === categoryId ? null : categoryId;
  renderCategories();
  renderTasks();
}

async function createCategory(event) {
  event.preventDefault();
  const ad = elements.categoryName.value.trim();
  if (!ad) return;

  const { error } = await supabaseClient
    .from(TABLES.categories)
    .insert({ ad, renk: elements.categoryColor.value.toUpperCase() });

  if (error) {
    const message = error.code === "23505" ? "Bu adda bir kategori zaten var" : error.message;
    alert(`Kategori eklenemedi: ${message}`);
    return;
  }

  elements.categoryName.value = "";
  loadCategories();
}

async function deleteCategory(category) {
  if (!confirm(`"${category.ad}" kategorisi silinsin mi? Görevler silinmez, kategorisiz kalır.`)) return;

  const { error } = await supabaseClient.from(TABLES.categories).delete().eq("id", category.id);
  if (error) {
    showError("Kategori silinemedi", error);
    return;
  }
  loadAll();
}

// ---------- Görevler ----------

function getSelectedPriority() {
  return elements.taskForm.querySelector('input[name="priority"]:checked').value;
}

async function createTask(event) {
  event.preventDefault();

  const title = elements.taskTitleInput.value.trim();
  if (!title) return;

  const { error } = await supabaseClient.from(TABLES.tasks).insert({
    title,
    priority: getSelectedPriority(),
    kategori_id: elements.taskCategorySelect.value || null,
    son_tarih: elements.taskDueInput.value || null,
  });

  if (error) {
    showError("Görev eklenemedi", error);
    return;
  }

  elements.taskTitleInput.value = "";
  elements.taskDueInput.value = "";
  elements.taskTitleInput.focus();
  loadTasks();
}

async function updateTask(task, changes) {
  const { error } = await supabaseClient.from(TABLES.tasks).update(changes).eq("id", task.id);

  if (error) {
    showError("Görev güncellenemedi", error);
    renderTasks();
    return false;
  }

  await loadTasks();
  return true;
}

async function deleteTask(task) {
  if (!confirm(`"${task.title}" silinsin mi?`)) return;

  const { error } = await supabaseClient.from(TABLES.tasks).delete().eq("id", task.id);

  if (error) {
    showError("Görev silinemedi", error);
    return;
  }

  if (state.openTaskId === task.id) state.openTaskId = null;
  loadTasks();
}

function toggleTaskDetails(task) {
  state.openTaskId = state.openTaskId === task.id ? null : task.id;
  renderTasks();
}

function setActiveFilter(filterButton) {
  elements.filterButtons.forEach((button) => {
    const isActive = button === filterButton;
    button.classList.toggle("active", isActive);
    button.setAttribute("aria-pressed", String(isActive));
  });
  state.activeFilter = filterButton.dataset.filter;
  renderTasks();
}

function createTaskCheckbox(task) {
  const checkbox = createElement("input", "task-check");
  checkbox.type = "checkbox";
  checkbox.checked = task.is_done;
  checkbox.setAttribute("aria-label", `${task.title} tamamlandı`);
  checkbox.addEventListener("change", () => updateTask(task, { is_done: !task.is_done }));
  return checkbox;
}

function createTaskMeta(task) {
  const meta = createElement("span", "task-meta");

  if (task.kategori_adi) {
    const category = createElement("span", "task-category");
    const dot = createElement("i", "dot");
    dot.style.background = task.kategori_renk;
    dot.setAttribute("aria-hidden", "true");
    category.append(dot, task.kategori_adi);
    meta.append(category);
  }

  if (task.son_tarih) {
    const status = STATUS_LABELS[task.durum];
    const due = createElement("span", `task-due ${task.durum}`);
    due.textContent = status && !task.is_done ? `${formatDate(task.son_tarih)} · ${status}` : formatDate(task.son_tarih);
    meta.append(due);
  }

  if (task.yorum_sayisi > 0) {
    meta.append(createElement("span", "task-comments", `${task.yorum_sayisi} yorum`));
  }

  return meta;
}

function createTaskBody(task) {
  const body = createElement("button", "task-body");
  body.type = "button";
  body.setAttribute("aria-expanded", String(state.openTaskId === task.id));
  body.append(createElement("span", "task-title", task.title), createTaskMeta(task));
  body.addEventListener("click", () => toggleTaskDetails(task));
  return body;
}

function createPriorityLabel(task) {
  const label = createElement("span", "task-priority");
  const dot = createElement("i", `dot ${task.priority}`);
  dot.setAttribute("aria-hidden", "true");
  label.append(dot, PRIORITY_LABELS[task.priority] ?? task.priority);
  return label;
}

function createDeleteButton(task) {
  const button = createElement("button", "task-delete", "Sil");
  button.type = "button";
  button.setAttribute("aria-label", `${task.title} görevini sil`);
  button.addEventListener("click", () => deleteTask(task));
  return button;
}

function createEditForm(task) {
  const form = createElement("form", "edit-form");

  const titleInput = createElement("input", "edit-title");
  titleInput.type = "text";
  titleInput.value = task.title;
  titleInput.maxLength = 200;
  titleInput.required = true;
  titleInput.setAttribute("aria-label", "Görev başlığı");

  const priority = createElement("select", "select");
  priority.setAttribute("aria-label", "Öncelik");
  Object.entries(PRIORITY_LABELS).forEach(([value, label]) => {
    const option = createElement("option", null, label);
    option.value = value;
    priority.append(option);
  });
  priority.value = task.priority;

  const category = createElement("select", "select");
  category.setAttribute("aria-label", "Kategori");
  renderCategoryOptions(category, task.kategori_id);

  const due = createElement("input", "select");
  due.type = "date";
  due.value = task.son_tarih ?? "";
  due.setAttribute("aria-label", "Son tarih");

  const save = createElement("button", "button button-primary button-small", "Kaydet");
  save.type = "submit";

  const row = createElement("div", "edit-row");
  row.append(priority, category, due, save);
  form.append(titleInput, row);

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    const title = titleInput.value.trim();
    if (!title) return;
    save.disabled = true;
    await updateTask(task, {
      title,
      priority: priority.value,
      kategori_id: category.value || null,
      son_tarih: due.value || null,
    });
    save.disabled = false;
  });

  return form;
}

function createCommentsSection(task) {
  const section = createElement("section", "comments");
  section.append(createElement("h3", "section-label", "Yorumlar"));

  const list = createElement("ul", "comment-list");
  list.append(createElement("li", "comment-empty", "Yükleniyor..."));
  section.append(list);

  const form = createElement("form", "comment-form");
  const input = createElement("input");
  input.type = "text";
  input.placeholder = "Yorum yaz";
  input.maxLength = 500;
  input.required = true;
  input.setAttribute("aria-label", "Yeni yorum");
  const send = createElement("button", "button button-primary button-small", "Ekle");
  send.type = "submit";
  form.append(input, send);
  section.append(form);

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    const icerik = input.value.trim();
    if (!icerik) return;

    const { error } = await supabaseClient.from(TABLES.comments).insert({ gorev_id: task.id, icerik });
    if (error) {
      showError("Yorum eklenemedi", error);
      return;
    }
    input.value = "";
    await loadComments(task, list);
    loadTasks();
  });

  loadComments(task, list);
  return section;
}

async function loadComments(task, list) {
  const { data, error } = await supabaseClient
    .from(TABLES.comments)
    .select("id, icerik, created_at")
    .eq("gorev_id", task.id)
    .order("created_at");

  if (error) {
    list.replaceChildren(createElement("li", "comment-empty", `Yorumlar yüklenemedi: ${error.message}`));
    return;
  }

  if (data.length === 0) {
    list.replaceChildren(createElement("li", "comment-empty", "Henüz yorum yok."));
    return;
  }

  list.replaceChildren(
    ...data.map((comment) => {
      const item = createElement("li", "comment");
      const date = new Date(comment.created_at).toLocaleDateString("tr-TR", { day: "numeric", month: "short" });
      const remove = createElement("button", "text-button comment-delete", "Sil");
      remove.type = "button";
      remove.addEventListener("click", async () => {
        const { error: deleteError } = await supabaseClient.from(TABLES.comments).delete().eq("id", comment.id);
        if (deleteError) {
          showError("Yorum silinemedi", deleteError);
          return;
        }
        await loadComments(task, list);
        loadTasks();
      });
      item.append(createElement("p", "comment-text", comment.icerik), createElement("span", "comment-date", date), remove);
      return item;
    })
  );
}

function createTaskItem(task) {
  const item = createElement("li", "task");
  item.classList.toggle("done", task.is_done);
  item.classList.toggle("open", state.openTaskId === task.id);
  item.append(createTaskCheckbox(task), createTaskBody(task), createPriorityLabel(task), createDeleteButton(task));

  if (state.openTaskId === task.id) {
    const details = createElement("div", "task-details");
    details.append(createEditForm(task), createCommentsSection(task));
    item.append(details);
  }
  return item;
}

function describeOpenTasks(openCount, totalCount) {
  if (totalCount === 0) return "Liste boş.";
  if (openCount === 0) return "Hepsi tamamlandı.";
  return `${openCount} görev seni bekliyor.`;
}

function getCategoryTasks() {
  if (!state.activeCategoryId) return state.tasks;
  return state.tasks.filter((task) => task.kategori_id === state.activeCategoryId);
}

function renderTaskCount(categoryTasks) {
  const openCount = state.tasks.filter(FILTERS.aktif).length;
  elements.taskCount.textContent = describeOpenTasks(openCount, state.tasks.length);

  elements.filterCounts.forEach((counter) => {
    if (!counter.dataset.count) return;
    counter.textContent = categoryTasks.filter(FILTERS[counter.dataset.count]).length;
  });
}

function renderActiveCategory() {
  const category = state.categories.find((item) => item.id === state.activeCategoryId);
  elements.activeCategory.classList.toggle("hidden", !category);
  if (!category) return;

  const clear = createElement("button", "text-button", "Tümünü göster");
  clear.type = "button";
  clear.addEventListener("click", () => toggleCategoryFilter(category.id));
  elements.activeCategory.replaceChildren(`Kategori: ${category.ad} · `, clear);
}

function renderEmptyState(visibleCount) {
  const isEmpty = visibleCount === 0;
  elements.emptyState.classList.toggle("hidden", !isEmpty);
  if (isEmpty) {
    elements.emptyState.textContent = state.activeCategoryId
      ? "Bu kategoride gösterilecek görev yok."
      : EMPTY_MESSAGES[state.activeFilter];
  }
}

function renderTasks() {
  const categoryTasks = getCategoryTasks();
  const visibleTasks = categoryTasks.filter(FILTERS[state.activeFilter]);
  elements.taskList.replaceChildren(...visibleTasks.map(createTaskItem));
  renderActiveCategory();
  renderEmptyState(visibleTasks.length);
  renderTaskCount(categoryTasks);
}

// ---------- Rapor (View'lardan) ----------

async function loadReport() {
  const [report, upcoming] = await Promise.all([
    supabaseClient.from(VIEWS.categoryReport).select("*").order("toplam", { ascending: false }),
    supabaseClient
      .from(VIEWS.taskDetails)
      .select("title, son_tarih, durum, priority, kategori_adi, kategori_renk")
      .in("durum", ["gecikti", "bugun", "bu_hafta"])
      .order("son_tarih"),
  ]);

  if (report.error) {
    showError("Rapor yüklenemedi", report.error);
    return;
  }
  if (upcoming.error) {
    showError("Yaklaşan görevler yüklenemedi", upcoming.error);
    return;
  }

  renderReportCards(report.data);
  renderReportTable(report.data);
  renderUpcoming(upcoming.data);
}

function renderReportCards(rows) {
  const sum = (key) => rows.reduce((total, row) => total + row[key], 0);
  const total = sum("toplam");
  const done = sum("tamamlanan");
  const cards = [
    ["Toplam görev", total],
    ["Tamamlanan", done],
    ["Geciken", sum("geciken")],
    ["Tamamlanma", total ? `%${Math.round((100 * done) / total)}` : "%0"],
  ];

  elements.reportCards.replaceChildren(
    ...cards.map(([label, value]) => {
      const card = createElement("div", "report-card");
      card.append(createElement("span", "report-card-value", value), createElement("span", "report-card-label", label));
      return card;
    })
  );
}

function renderReportTable(rows) {
  if (rows.length === 0) {
    const row = createElement("tr");
    const cell = createElement("td", "report-empty", "Henüz görev yok.");
    cell.colSpan = 7;
    row.append(cell);
    elements.reportTableBody.replaceChildren(row);
    return;
  }

  elements.reportTableBody.replaceChildren(
    ...rows.map((row) => {
      const tr = createElement("tr");

      const name = createElement("th");
      name.scope = "row";
      const dot = createElement("i", "dot");
      dot.style.background = row.kategori_renk;
      dot.setAttribute("aria-hidden", "true");
      name.append(dot, ` ${row.kategori_adi}`);

      const progress = createElement("td");
      const bar = createElement("span", "progress");
      const fill = createElement("span", "progress-fill");
      fill.style.width = `${row.tamamlanma_yuzdesi}%`;
      bar.append(fill);
      progress.append(bar, createElement("span", "progress-label", `%${row.tamamlanma_yuzdesi}`));

      const late = createElement("td", row.geciken > 0 ? "late" : "", row.geciken);

      tr.append(
        name,
        createElement("td", "", row.toplam),
        createElement("td", "", row.tamamlanan),
        createElement("td", "", row.aktif),
        late,
        createElement("td", "", row.acil),
        progress
      );
      return tr;
    })
  );
}

function renderUpcoming(tasks) {
  if (tasks.length === 0) {
    elements.reportUpcoming.replaceChildren(createElement("li", "comment-empty", "Geciken ya da bu hafta biten görev yok."));
    return;
  }

  elements.reportUpcoming.replaceChildren(
    ...tasks.map((task) => {
      const item = createElement("li", "upcoming");
      const due = createElement("span", `task-due ${task.durum}`, `${formatDate(task.son_tarih)} · ${STATUS_LABELS[task.durum]}`);
      const meta = createElement("span", "task-meta");
      if (task.kategori_adi) {
        const dot = createElement("i", "dot");
        dot.style.background = task.kategori_renk;
        const category = createElement("span", "task-category");
        category.append(dot, task.kategori_adi);
        meta.append(category);
      }
      meta.append(createPriorityLabel(task));
      item.append(due, createElement("span", "upcoming-title", task.title), meta);
      return item;
    })
  );
}

// ---------- Tema (yalnızca tarayıcıda saklanır) ----------

const THEME_STORAGE_KEY = "tema";
const THEME_NAMES = {
  varsayilan: "Varsayılan",
  koyu: "Koyu",
  okyanus: "Okyanus",
  orman: "Orman",
  karpuz: "Karpuz",
  mor: "Mor",
  gul: "Gül",
  gece: "Gece",
  kizil: "Kızıl",
};

function readSavedTheme() {
  try {
    return localStorage.getItem(THEME_STORAGE_KEY) || "varsayilan";
  } catch {
    return "varsayilan";
  }
}

function applyTheme(theme) {
  if (theme === "varsayilan") {
    delete document.documentElement.dataset.theme;
  } else {
    document.documentElement.dataset.theme = theme;
  }

  try {
    localStorage.setItem(THEME_STORAGE_KEY, theme);
  } catch {
    // Tarayıcı kaydetmeye izin vermezse tema yalnızca bu oturumda kalır.
  }

  const background = getComputedStyle(document.body).getPropertyValue("--fog").trim();
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", background);

  document.querySelectorAll(".theme-swatch").forEach((button) => {
    const isActive = button.dataset.themeValue === theme;
    button.classList.toggle("active", isActive);
    button.setAttribute("aria-pressed", String(isActive));
  });
  const nameLabel = document.getElementById("theme-name");
  if (nameLabel) nameLabel.textContent = THEME_NAMES[theme] ?? "";
}

function bindThemePicker() {
  document.querySelectorAll(".theme-swatch").forEach((button) =>
    button.addEventListener("click", () => applyTheme(button.dataset.themeValue))
  );
  applyTheme(readSavedTheme());
}

// ---------- Başlatma ----------

function bindEvents() {
  elements.authForm.addEventListener("submit", handleAuthSubmit);
  elements.authToggle.addEventListener("click", toggleAuthMode);
  elements.logoutButton.addEventListener("click", handleLogout);
  elements.taskForm.addEventListener("submit", createTask);
  elements.categoryForm.addEventListener("submit", createCategory);
  elements.filterButtons.forEach((button) => button.addEventListener("click", () => setActiveFilter(button)));
  elements.viewTabs.forEach((tab) => tab.addEventListener("click", () => setActiveView(tab.dataset.view)));
}

async function init() {
  bindEvents();
  bindThemePicker();
  supabaseClient.auth.onAuthStateChange((_event, session) => renderSession(session));
  const { data } = await supabaseClient.auth.getSession();
  renderSession(data.session);
}

init();
