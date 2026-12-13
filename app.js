const supabaseClient = supabase.createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY);

const TASKS_TABLE = "tasks";
const MAILS_TABLE = "kullanici_mailleri";
const MIN_PASSWORD_LENGTH = 6;

const PRIORITY_LABELS = {
  dusuk: "Düşük",
  orta: "Orta",
  yuksek: "Yüksek",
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

const elements = {
  authSection: document.getElementById("auth-section"),
  authForm: document.getElementById("auth-form"),
  authFormTitle: document.getElementById("auth-form-title"),
  authMessage: document.getElementById("auth-message"),
  authSubmit: document.getElementById("auth-submit"),
  authToggle: document.getElementById("auth-toggle"),
  authSwitchText: document.getElementById("auth-switch-text"),
  emailInput: document.getElementById("email"),
  passwordInput: document.getElementById("password"),
  passwordHint: document.getElementById("password-hint"),
  appSection: document.getElementById("app-section"),
  todayWeekday: document.getElementById("today-weekday"),
  todayDate: document.getElementById("today-date"),
  userEmail: document.getElementById("user-email"),
  logoutButton: document.getElementById("logout-btn"),
  taskForm: document.getElementById("task-form"),
  taskTitleInput: document.getElementById("task-title"),
  taskList: document.getElementById("task-list"),
  taskCount: document.getElementById("task-count"),
  emptyState: document.getElementById("empty-state"),
  filterButtons: document.querySelectorAll(".filter"),
  filterCounts: document.querySelectorAll(".filter-count"),
};

const state = {
  tasks: [],
  activeFilter: "hepsi",
  authMode: "login",
};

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

function renderToday() {
  const now = new Date();
  elements.todayWeekday.textContent = now.toLocaleDateString("tr-TR", { weekday: "long" });
  elements.todayDate.textContent = now.toLocaleDateString("tr-TR", { day: "numeric", month: "long" });
}

function showAuthScreen() {
  elements.appSection.classList.add("hidden");
  elements.authSection.classList.remove("hidden");
  state.tasks = [];
  elements.taskList.replaceChildren();
}

function showAppScreen(user) {
  elements.authSection.classList.add("hidden");
  elements.appSection.classList.remove("hidden");
  elements.userEmail.textContent = user.email;
  renderToday();
  loadUserEmail(user);
  loadTasks();
}

function renderSession(session) {
  if (session) {
    showAppScreen(session.user);
  } else {
    showAuthScreen();
  }
}

async function loadUserEmail(user) {
  const { data, error } = await supabaseClient
    .from(MAILS_TABLE)
    .select("email")
    .eq("user_id", user.id)
    .maybeSingle();

  if (!error && data) {
    elements.userEmail.textContent = data.email;
  }
}

async function loadTasks() {
  const { data, error } = await supabaseClient
    .from(TASKS_TABLE)
    .select("*")
    .order("created_at", { ascending: false });

  if (error) {
    alert(`Görevler yüklenemedi: ${error.message}`);
    return;
  }

  state.tasks = data;
  renderTasks();
}

function getSelectedPriority() {
  return elements.taskForm.querySelector('input[name="priority"]:checked').value;
}

async function createTask(event) {
  event.preventDefault();

  const title = elements.taskTitleInput.value.trim();
  if (!title) return;

  const { data, error } = await supabaseClient
    .from(TASKS_TABLE)
    .insert({ title, priority: getSelectedPriority() })
    .select()
    .single();

  if (error) {
    alert(`Görev eklenemedi: ${error.message}`);
    return;
  }

  state.tasks.unshift(data);
  elements.taskTitleInput.value = "";
  elements.taskTitleInput.focus();
  renderTasks();
}

async function toggleTaskDone(task) {
  const isDone = !task.is_done;

  const { error } = await supabaseClient
    .from(TASKS_TABLE)
    .update({ is_done: isDone })
    .eq("id", task.id);

  if (error) {
    alert(`Görev güncellenemedi: ${error.message}`);
    renderTasks();
    return;
  }

  task.is_done = isDone;
  renderTasks();
}

async function deleteTask(task) {
  if (!confirm(`"${task.title}" silinsin mi?`)) return;

  const { error } = await supabaseClient.from(TASKS_TABLE).delete().eq("id", task.id);

  if (error) {
    alert(`Görev silinemedi: ${error.message}`);
    return;
  }

  state.tasks = state.tasks.filter((item) => item.id !== task.id);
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
  const checkbox = document.createElement("input");
  checkbox.type = "checkbox";
  checkbox.className = "task-check";
  checkbox.checked = task.is_done;
  checkbox.setAttribute("aria-label", `${task.title} tamamlandı`);
  checkbox.addEventListener("change", () => toggleTaskDone(task));
  return checkbox;
}

function createTaskTitle(task) {
  const title = document.createElement("span");
  title.className = "task-title";
  title.textContent = task.title;
  return title;
}

function createPriorityLabel(task) {
  const label = document.createElement("span");
  label.className = "task-priority";

  const dot = document.createElement("i");
  dot.className = `dot ${task.priority}`;
  dot.setAttribute("aria-hidden", "true");

  label.append(dot, PRIORITY_LABELS[task.priority] ?? task.priority);
  return label;
}

function createDeleteButton(task) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "task-delete";
  button.textContent = "Sil";
  button.setAttribute("aria-label", `${task.title} görevini sil`);
  button.addEventListener("click", () => deleteTask(task));
  return button;
}

function createTaskItem(task) {
  const item = document.createElement("li");
  item.className = "task";
  item.classList.toggle("done", task.is_done);
  item.append(
    createTaskCheckbox(task),
    createTaskTitle(task),
    createPriorityLabel(task),
    createDeleteButton(task)
  );
  return item;
}

function describeOpenTasks(openCount, totalCount) {
  if (totalCount === 0) return "Liste boş.";
  if (openCount === 0) return "Hepsi tamamlandı.";
  return `${openCount} görev seni bekliyor.`;
}

function renderTaskCount() {
  const openCount = state.tasks.filter(FILTERS.aktif).length;
  elements.taskCount.textContent = describeOpenTasks(openCount, state.tasks.length);

  elements.filterCounts.forEach((counter) => {
    counter.textContent = state.tasks.filter(FILTERS[counter.dataset.count]).length;
  });
}

function renderEmptyState(visibleCount) {
  const isEmpty = visibleCount === 0;
  elements.emptyState.classList.toggle("hidden", !isEmpty);
  if (isEmpty) elements.emptyState.textContent = EMPTY_MESSAGES[state.activeFilter];
}

function renderTasks() {
  const visibleTasks = state.tasks.filter(FILTERS[state.activeFilter]);
  elements.taskList.replaceChildren(...visibleTasks.map(createTaskItem));
  renderEmptyState(visibleTasks.length);
  renderTaskCount();
}

function bindEvents() {
  elements.authForm.addEventListener("submit", handleAuthSubmit);
  elements.authToggle.addEventListener("click", toggleAuthMode);
  elements.logoutButton.addEventListener("click", handleLogout);
  elements.taskForm.addEventListener("submit", createTask);
  elements.filterButtons.forEach((button) =>
    button.addEventListener("click", () => setActiveFilter(button))
  );
}

async function init() {
  bindEvents();
  supabaseClient.auth.onAuthStateChange((_event, session) => renderSession(session));
  const { data } = await supabaseClient.auth.getSession();
  renderSession(data.session);
}

init();
