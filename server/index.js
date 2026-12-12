require("dotenv").config()
require("./configuration/firebase.js") // Initialize Firebase Admin
const express = require("express")
const app = express()
const handlehome = require("./routes/home.js")
const adminRoutes = require("./routes/admin.js")
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

const handlePatientRoute = require("./routes/patient.js")
const { doctorRouter } = require("./routes/doctor.js")
const nurseRoutes = require("./routes/nurse.js");
const erRoutes = require("./routes/er.js");
const intelligenceRoutes = require("./routes/intelligence.js");
const assistantRoutes = require("./routes/assistant.js");
const familyCareRoutes = require("./routes/familyCare.js");
const dischargeRoutes = require("./routes/discharge.js");
const careLoopRoutes = require("./routes/careLoop.js");
const consentRoutes = require("./routes/consent.js");
const handoffRoutes = require("./routes/handoff.js");
const careCoordinationRoutes = require("./routes/careCoordination.js");
const adminApiRoutes = require("./routes/adminApi.js");
const superAdminRoutes = require("./routes/superAdmin.js");
const demoRoutes = require("./routes/demo.js");
const { createRateLimiter } = require("./middlewares/rateLimit.js");
const newsRoute = require("./routes/news.js");
const handlePayment = require("./routes/payment.js")
const { ensureDefaultHospital } = require("./model/hospitalModel.js");
const { ensureDefaultWorkflowRules } = require("./services/careLoopService.js");
const { ensureOwnerSuperAdminFromEnv } = require("./services/ownerService.js");
const { startErCronJobs } = require("./services/er/erCron.js");
const port = process.env.PORT || 5000;
const mongoose = require("mongoose");
const path = require("path");
const cors = require("cors");

const corsOrigins = process.env.CORS_ORIGIN
    ? process.env.CORS_ORIGIN.split(",").map((s) => s.trim()).filter(Boolean)
    : null;
app.set("trust proxy", 1);
app.use(cors(corsOrigins ? { origin: corsOrigins, credentials: true } : undefined));
app.set("view engine", "ejs");
app.set("views", path.resolve("./views"));

// Database connection (requires MONGODB_URI in environment)
const mongoUri = process.env.MONGODB_URI;
if (!mongoUri) {
    console.error("FATAL: MONGODB_URI is not set in server/.env");
    process.exit(1);
}

mongoose.connect(mongoUri)
    .then(async () => {
        console.log("MongoDB connected successfully");
        try {
            await ensureDefaultHospital();
            await ensureDefaultWorkflowRules();
            await ensureOwnerSuperAdminFromEnv().catch((e) => {
                console.warn("Owner super admin bootstrap notice:", e.message);
            });
            startErCronJobs();
        } catch (err) {
            console.error("Default hospital seed warning:", err.message);
        }
    })
    .catch((err) => {
        console.error("MongoDB connection error:", err.message);
        process.exit(1);
    });

app.get("/", (req, res) => {
    res.json({
        status: "ok",
        service: "ConsultOne API",
        dbConnected: mongoose.connection.readyState === 1,
    });
});

// Apply protective rate limiting on auth & AI routes
const authLimiter = createRateLimiter({ windowMs: 60 * 1000, max: 120 });
const aiLimiter = createRateLimiter({ windowMs: 60 * 1000, max: 120 });
app.use(["/patient/login", "/patient/signup", "/doctor/signin", "/doctor/signup", "/nurse/login", "/nurse/signup", "/admin-api/login", "/super-admin/auth/login"], authLimiter);
app.use(["/assistant", "/home/gemini", "/home/analyze-Report"], aiLimiter);

// route for the patient ---->
app.use("/patient", handlePatientRoute);
app.use("/doctor", doctorRouter);
app.use("/nurse", nurseRoutes);
app.use("/er", erRoutes);
app.use("/intelligence", intelligenceRoutes);
app.use("/assistant", assistantRoutes);
app.use("/family", familyCareRoutes);
app.use("/discharge", dischargeRoutes);
app.use("/careloop", careLoopRoutes);
app.use("/consent", consentRoutes);
app.use("/handoff", handoffRoutes);
app.use("/care", careCoordinationRoutes);
app.use("/admin-api", adminApiRoutes);
app.use("/super-admin", superAdminRoutes);
app.use("/demo", demoRoutes);
app.use("/home", handlehome);
app.use("/news", newsRoute);
app.use("/payment", handlePayment);
app.use("/admin", adminRoutes);

// Global JSON error handler (prevents stack trace exposure in production)
app.use((err, req, res, next) => {
    console.error("Unhandled Express error:", err.message);
    if (err && err.code === "LIMIT_FILE_SIZE") {
        return res.status(413).json({ error: "Uploaded file exceeds maximum allowed size (12 MB)" });
    }
    const status = err.status || err.statusCode || 500;
    const isProd = process.env.NODE_ENV === "production";
    res.status(status).json({
        error: isProd && status >= 500 ? "Internal server error" : (err.message || "Internal server error"),
    });
});

app.listen(port, "0.0.0.0", () => {
    console.log(`server started on 0.0.0.0:${port}`);
})
