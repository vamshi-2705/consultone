require("dotenv").config()
const  express =require("express")
const app=express()
const bcrypt = require("bcryptjs");
app.use(express.json()); 
const handlePatientRoute = require("./routes/patient.js")
const { doctorRouter } = require("./routes/doctor.js")
const newsRoute = require("./routes/news.js");
const port=process.env.PORT||5000;
const mongoose =require("mongoose")
const cors=require("cors")

//database connected-------->
mongoose.connect ("mongodb+srv://orbital:orbital1058@cluster0.ediaafr.mongodb.net/Consultone").then(()=>{
    console.log("database connect ho gya")
})
app.listen(port,()=>{
    console.log("server started");
})
// route for the patient ---->
app.use("/patient",handlePatientRoute);
app.use("/doctor", doctorRouter);
// news route
app.use("/news", newsRoute);
